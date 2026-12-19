-- Electro Content AI · Migración 002 · Funciones de WF00/WF01 y datos iniciales
-- Toda la lógica de registro, costos y límites vive en SQL para que sea determinista y se pueda probar sin n8n.

BEGIN;

-- ---------------------------------------------------------------- Datos iniciales de configuración
INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('modo_prueba',               'true',  'Modo de prueba global. Mientras sea true ningún workflow puede enviar a clientes ni modificar contactos.'),
 ('limite_costo_mensual_usd',  '40',    'Tope de gasto OpenAI por mes calendario (USD). Al alcanzarlo se bloquean nuevas llamadas.'),
 ('alerta_costo_mensual_pct',  '0.8',   'Fracción del tope mensual a partir de la cual se alerta.'),
 ('limite_costo_ejecucion_usd','1.5',   'Tope de gasto OpenAI por ejecución (USD).'),
 ('limites_agente',            '{"max_iteraciones": 8, "max_llamadas_herramientas": 15, "max_tokens_totales": 120000, "timeout_segundos": 300, "max_reintentos": 2}',
                                         'Límites por defecto de los agentes ReAct.'),
 ('mailchimp',                 '{"audiencia_principal": "c1b7316800", "datacenter": "us17", "max_campanas_auditoria": 2000}',
                                         'Parámetros de lectura de Mailchimp.'),
 ('notificaciones',            '{"email_errores": true}', 'Avisos de errores de workflows ECAI.')
ON CONFLICT (clave) DO NOTHING;

-- Precios de OpenAI verificados el 2026-12-19 en https://developers.openai.com/api/docs/pricing (tier estándar, contexto corto).
INSERT INTO ecai.modelos (rol, modelo, temperatura, max_tokens_salida, precio_input_1m, precio_cached_1m, precio_output_1m, notas) VALUES
 ('clasificador', 'gpt-6-luna',    0.00, 1000,  0.10, 0.01,  0.50, 'Clasificación, extracción, validaciones baratas'),
 ('redactor',     'gpt-6.1-terra', 0.70, 4000,  1.00, 0.05,  5.00, 'Redacción de emails'),
 ('revisor',      'gpt-6.1-terra', 0.20, 2000,  1.00, 0.05,  5.00, 'Revisión editorial'),
 ('investigador', 'gpt-6.2-sol',   0.20, 6000,  2.00, 0.10, 10.00, 'Agente investigador ReAct'),
 ('analista',     'gpt-6.2-sol',   0.20, 6000,  2.00, 0.10, 10.00, 'Agente analista de resultados'),
 ('planificador', 'gpt-6.3-astra', 0.40, 8000,  8.00, 0.40, 40.00, 'Plan editorial mensual')
ON CONFLICT (rol) DO NOTHING;

INSERT INTO ecai.prompts (clave, version, rol_modelo, sistema, plantilla, variables, estado, notas) VALUES
 ('sistema.prueba_humo', 1, 'clasificador',
  'Sos un componente de prueba de Electro Content AI. Respondé solo con JSON válido.',
  'Devolvé {"ok": true, "eco": "{{texto}}"}', '["texto"]', 'activo', 'Prueba de extremo a extremo de WF00 · OpenAI')
ON CONFLICT (clave, version) DO NOTHING;

CREATE OR REPLACE FUNCTION ecai.modo_prueba() RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT COALESCE((SELECT (valor)::text::boolean FROM ecai.config WHERE clave = 'modo_prueba'), true);
$$;

-- ---------------------------------------------------------------- Presupuesto y costos
CREATE OR REPLACE FUNCTION ecai.presupuesto_estado(p_ejecucion uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH lim AS (
    SELECT (SELECT valor::text::numeric FROM ecai.config WHERE clave = 'limite_costo_mensual_usd')   AS mensual,
           (SELECT valor::text::numeric FROM ecai.config WHERE clave = 'limite_costo_ejecucion_usd') AS por_ejecucion,
           (SELECT valor::text::numeric FROM ecai.config WHERE clave = 'alerta_costo_mensual_pct')   AS alerta
  ), uso AS (
    SELECT COALESCE(sum(costo_usd) FILTER (WHERE creado_en >= date_trunc('month', now() AT TIME ZONE 'America/Argentina/Buenos_Aires') AT TIME ZONE 'America/Argentina/Buenos_Aires'), 0) AS mes,
           COALESCE(sum(costo_usd) FILTER (WHERE p_ejecucion IS NOT NULL AND ejecucion_id = p_ejecucion), 0) AS ejecucion
    FROM ecai.consumo_ia
  )
  SELECT jsonb_build_object(
    'gastado_mes_usd', round(uso.mes, 4), 'limite_mes_usd', lim.mensual,
    'gastado_ejecucion_usd', round(uso.ejecucion, 4), 'limite_ejecucion_usd', lim.por_ejecucion,
    'alerta', uso.mes >= lim.mensual * lim.alerta,
    'bloqueado', uso.mes >= lim.mensual OR uso.ejecucion >= lim.por_ejecucion,
    'motivo', CASE WHEN uso.mes >= lim.mensual THEN 'limite_mensual'
                   WHEN uso.ejecucion >= lim.por_ejecucion THEN 'limite_ejecucion' END)
  FROM lim, uso;
$$;

CREATE OR REPLACE FUNCTION ecai.registrar_consumo(
  p_ejecucion uuid, p_workflow text, p_componente text, p_rol text, p_modelo text,
  p_usage jsonb, p_prompt_clave text DEFAULT NULL, p_prompt_version integer DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  m ecai.modelos%ROWTYPE;
  t_in int := COALESCE((p_usage->>'prompt_tokens')::int, (p_usage->>'input_tokens')::int, 0);
  t_cached int := COALESCE((p_usage->'prompt_tokens_details'->>'cached_tokens')::int, (p_usage->'input_tokens_details'->>'cached_tokens')::int, 0);
  t_out int := COALESCE((p_usage->>'completion_tokens')::int, (p_usage->>'output_tokens')::int, 0);
  costo numeric;
BEGIN
  SELECT * INTO m FROM ecai.modelos WHERE rol = p_rol OR (p_rol IS NULL AND modelo = p_modelo) ORDER BY (rol = p_rol) DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Modelo sin precio configurado: rol=%, modelo=%', p_rol, p_modelo; END IF;
  costo := ((t_in - t_cached) * m.precio_input_1m + t_cached * m.precio_cached_1m + t_out * m.precio_output_1m) / 1000000.0;
  INSERT INTO ecai.consumo_ia (ejecucion_id, workflow, componente, rol_modelo, modelo, prompt_clave, prompt_version,
                               tokens_input, tokens_cached, tokens_output, costo_usd, modo_prueba)
  VALUES (p_ejecucion, p_workflow, p_componente, p_rol, p_modelo, p_prompt_clave, p_prompt_version,
          t_in, t_cached, t_out, costo, ecai.modo_prueba());
  RETURN jsonb_build_object('costo_usd', round(costo, 6), 'tokens_input', t_in, 'tokens_cached', t_cached,
                            'tokens_output', t_out, 'presupuesto', ecai.presupuesto_estado(p_ejecucion));
END $$;

-- ---------------------------------------------------------------- Configuración
CREATE OR REPLACE FUNCTION ecai.config_obtener() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'config',  (SELECT jsonb_object_agg(clave, valor) FROM ecai.config),
    'modelos', (SELECT jsonb_object_agg(rol, jsonb_build_object('modelo', modelo, 'temperatura', temperatura,
                         'max_tokens_salida', max_tokens_salida)) FROM ecai.modelos WHERE activo),
    'presupuesto', ecai.presupuesto_estado(NULL)
  );
$$;

-- ---------------------------------------------------------------- Ejecuciones y errores
CREATE OR REPLACE FUNCTION ecai.ejecucion_iniciar(
  p_workflow text, p_n8n_execution_id text, p_parametros jsonb DEFAULT '{}', p_idempotency_key text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE r ecai.ejecuciones%ROWTYPE;
BEGIN
  IF p_idempotency_key IS NOT NULL THEN
    SELECT * INTO r FROM ecai.ejecuciones WHERE idempotency_key = p_idempotency_key;
    IF FOUND THEN
      RETURN jsonb_build_object('ejecucion_id', r.id, 'duplicada', true, 'estado_previo', r.estado, 'modo_prueba', r.modo_prueba);
    END IF;
  END IF;
  INSERT INTO ecai.ejecuciones (workflow, n8n_execution_id, idempotency_key, modo_prueba, parametros)
  VALUES (p_workflow, p_n8n_execution_id, p_idempotency_key, ecai.modo_prueba(), COALESCE(p_parametros, '{}'))
  RETURNING * INTO r;
  RETURN jsonb_build_object('ejecucion_id', r.id, 'duplicada', false, 'modo_prueba', r.modo_prueba,
                            'config', ecai.config_obtener());
END $$;

CREATE OR REPLACE FUNCTION ecai.ejecucion_finalizar(p_ejecucion uuid, p_estado text, p_resumen jsonb DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
  UPDATE ecai.ejecuciones SET estado = p_estado, resumen = p_resumen, finalizada_en = now()
   WHERE id = p_ejecucion AND estado = 'en_curso';
  IF NOT FOUND THEN RAISE EXCEPTION 'Ejecución % inexistente o ya finalizada', p_ejecucion; END IF;
  RETURN jsonb_build_object('ejecucion_id', p_ejecucion, 'estado', p_estado,
    'costo_usd', (SELECT COALESCE(sum(costo_usd), 0) FROM ecai.consumo_ia WHERE ejecucion_id = p_ejecucion));
END $$;

CREATE OR REPLACE FUNCTION ecai.registrar_error(
  p_workflow text, p_n8n_execution_id text, p_nodo text, p_mensaje text, p_detalle jsonb DEFAULT '{}'
) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v_ejec uuid; v_id bigint;
BEGIN
  SELECT id INTO v_ejec FROM ecai.ejecuciones
   WHERE n8n_execution_id = p_n8n_execution_id AND p_n8n_execution_id IS NOT NULL
   ORDER BY iniciada_en DESC LIMIT 1;
  INSERT INTO ecai.errores (ejecucion_id, workflow, n8n_execution_id, nodo, mensaje, detalle)
  VALUES (v_ejec, p_workflow, p_n8n_execution_id, p_nodo, left(COALESCE(p_mensaje, 'sin mensaje'), 2000), COALESCE(p_detalle, '{}'))
  RETURNING id INTO v_id;
  IF v_ejec IS NOT NULL THEN
    UPDATE ecai.ejecuciones SET estado = 'error', finalizada_en = now() WHERE id = v_ejec AND estado = 'en_curso';
  END IF;
  RETURN jsonb_build_object('error_id', v_id, 'ejecucion_id', v_ejec);
END $$;

-- ---------------------------------------------------------------- Prompts
CREATE OR REPLACE FUNCTION ecai.prompt_obtener(p_clave text, p_version integer DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE p ecai.prompts%ROWTYPE; m ecai.modelos%ROWTYPE;
BEGIN
  SELECT * INTO p FROM ecai.prompts WHERE clave = p_clave
     AND ((p_version IS NULL AND estado = 'activo') OR version = p_version);
  IF NOT FOUND THEN RAISE EXCEPTION 'Prompt no encontrado: % v%', p_clave, COALESCE(p_version::text, 'activa'); END IF;
  SELECT * INTO m FROM ecai.modelos WHERE rol = p.rol_modelo AND activo;
  RETURN jsonb_build_object('clave', p.clave, 'version', p.version, 'hash', p.hash, 'sistema', p.sistema,
    'plantilla', p.plantilla, 'variables', p.variables, 'rol_modelo', p.rol_modelo,
    'modelo', m.modelo, 'temperatura', m.temperatura, 'max_tokens_salida', m.max_tokens_salida);
END $$;

-- Publica una versión nueva y retira la anterior en una sola transacción.
CREATE OR REPLACE FUNCTION ecai.prompt_publicar(p_clave text, p_rol text, p_sistema text, p_plantilla text,
  p_variables jsonb DEFAULT '[]', p_notas text DEFAULT NULL) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v int;
BEGIN
  SELECT COALESCE(max(version), 0) + 1 INTO v FROM ecai.prompts WHERE clave = p_clave;
  UPDATE ecai.prompts SET estado = 'retirado' WHERE clave = p_clave AND estado = 'activo';
  INSERT INTO ecai.prompts (clave, version, rol_modelo, sistema, plantilla, variables, estado, notas)
  VALUES (p_clave, v, p_rol, p_sistema, p_plantilla, p_variables, 'activo', p_notas);
  RETURN ecai.prompt_obtener(p_clave, v);
END $$;

-- ---------------------------------------------------------------- Mailchimp: guardado de la auditoría (WF01)
CREATE OR REPLACE FUNCTION ecai.mc_guardar_auditoria(p_ejecucion uuid, p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE n_aud int; n_est int; n_tie int; n_cam int; n_met int;
BEGIN
  INSERT INTO ecai.mc_audiencias (id, nombre, stats, datos, capturado_en)
  SELECT a->>'id', a->>'name', a->'stats', a, now() FROM jsonb_array_elements(COALESCE(p->'audiencias', '[]')) a
  ON CONFLICT (id) DO UPDATE SET nombre = EXCLUDED.nombre, stats = EXCLUDED.stats, datos = EXCLUDED.datos, capturado_en = now();
  GET DIAGNOSTICS n_aud = ROW_COUNT;

  INSERT INTO ecai.mc_estructura (audiencia_id, tipo, id, nombre, miembros, datos, capturado_en)
  SELECT e->>'audiencia_id', e->>'tipo', e->>'id', e->>'nombre', (e->>'miembros')::int, e->'datos', now()
  FROM jsonb_array_elements(COALESCE(p->'estructura', '[]')) e
  ON CONFLICT (audiencia_id, tipo, id) DO UPDATE SET nombre = EXCLUDED.nombre, miembros = EXCLUDED.miembros,
    datos = EXCLUDED.datos, capturado_en = now();
  GET DIAGNOSTICS n_est = ROW_COUNT;

  INSERT INTO ecai.mc_tiendas (id, audiencia_id, nombre, moneda, plataforma, datos, capturado_en)
  SELECT s->>'id', s->>'list_id', s->>'name', s->>'currency_code', s->>'platform', s, now()
  FROM jsonb_array_elements(COALESCE(p->'tiendas', '[]')) s
  ON CONFLICT (id) DO UPDATE SET nombre = EXCLUDED.nombre, moneda = EXCLUDED.moneda, plataforma = EXCLUDED.plataforma,
    datos = EXCLUDED.datos, capturado_en = now();
  GET DIAGNOSTICS n_tie = ROW_COUNT;

  INSERT INTO ecai.mc_campanas (id, web_id, tipo, estado, audiencia_id, segmento, asunto, preheader, titulo, enviada_en, destinatarios, datos, capturado_en)
  SELECT c->>'id', (c->>'web_id')::bigint, c->>'type', c->>'status', c->'recipients'->>'list_id', c->'recipients'->'segment_opts',
         c->'settings'->>'subject_line', c->'settings'->>'preview_text', c->'settings'->>'title',
         NULLIF(c->>'send_time', '')::timestamptz, (c->>'emails_sent')::int, c, now()
  FROM jsonb_array_elements(COALESCE(p->'campanas', '[]')) c
  ON CONFLICT (id) DO UPDATE SET estado = EXCLUDED.estado, segmento = EXCLUDED.segmento, asunto = EXCLUDED.asunto,
    preheader = EXCLUDED.preheader, titulo = EXCLUDED.titulo, enviada_en = EXCLUDED.enviada_en,
    destinatarios = EXCLUDED.destinatarios, datos = EXCLUDED.datos, capturado_en = now();
  GET DIAGNOSTICS n_cam = ROW_COUNT;

  INSERT INTO ecai.mc_metricas (campana_id, enviados, entregados, rebotes_duros, rebotes_blandos, aperturas_unicas, tasa_apertura,
                                clics_unicos, tasa_clic, bajas, quejas, pedidos, ingresos, moneda, datos)
  SELECT r->>'id', (r->>'emails_sent')::int,
         (r->>'emails_sent')::int - COALESCE((r->'bounces'->>'hard_bounces')::int, 0) - COALESCE((r->'bounces'->>'soft_bounces')::int, 0),
         (r->'bounces'->>'hard_bounces')::int, (r->'bounces'->>'soft_bounces')::int,
         (r->'opens'->>'unique_opens')::int, (r->'opens'->>'open_rate')::numeric,
         (r->'clicks'->>'unique_subscriber_clicks')::int, (r->'clicks'->>'click_rate')::numeric,
         (r->>'unsubscribed')::int, (r->>'abuse_reports')::int,
         (r->'ecommerce'->>'total_orders')::int, (r->'ecommerce'->>'total_revenue')::numeric, r->'ecommerce'->>'currency_code', r
  FROM jsonb_array_elements(COALESCE(p->'reportes', '[]')) r
  WHERE EXISTS (SELECT 1 FROM ecai.mc_campanas c WHERE c.id = r->>'id');
  GET DIAGNOSTICS n_met = ROW_COUNT;

  INSERT INTO ecai.mc_auditorias (ejecucion_id, resumen, hallazgos)
  VALUES (p_ejecucion, COALESCE(p->'resumen', '{}'), COALESCE(p->'hallazgos', '[]'));

  RETURN jsonb_build_object('audiencias', n_aud, 'estructura', n_est, 'tiendas', n_tie, 'campanas', n_cam, 'metricas', n_met);
END $$;

-- ---------------------------------------------------------------- Vistas de seguimiento
CREATE OR REPLACE VIEW ecai.v_costo_mensual AS
  SELECT date_trunc('month', creado_en AT TIME ZONE 'America/Argentina/Buenos_Aires')::date AS mes,
         workflow, componente, modelo, modo_prueba,
         count(*) AS llamadas, sum(tokens_input) AS tokens_input, sum(tokens_cached) AS tokens_cached,
         sum(tokens_output) AS tokens_output, round(sum(costo_usd), 4) AS costo_usd
  FROM ecai.consumo_ia GROUP BY 1, 2, 3, 4, 5;

CREATE OR REPLACE VIEW ecai.v_ejecuciones_recientes AS
  SELECT e.id, e.workflow, e.estado, e.modo_prueba, e.iniciada_en, e.finalizada_en,
         (SELECT COALESCE(sum(costo_usd), 0) FROM ecai.consumo_ia c WHERE c.ejecucion_id = e.id) AS costo_usd,
         (SELECT count(*) FROM ecai.errores r WHERE r.ejecucion_id = e.id) AS errores
  FROM ecai.ejecuciones e WHERE e.iniciada_en > now() - interval '30 days';

GRANT SELECT ON ecai.v_costo_mensual, ecai.v_ejecuciones_recientes TO ecai_rw, ecai_ro;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
GRANT EXECUTE ON FUNCTION ecai.config_obtener(), ecai.prompt_obtener(text, integer), ecai.presupuesto_estado(uuid) TO ecai_ro;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('002', 'Funciones de registro, costos, prompts y guardado de Mailchimp; datos iniciales')
ON CONFLICT (version) DO NOTHING;

COMMIT;
