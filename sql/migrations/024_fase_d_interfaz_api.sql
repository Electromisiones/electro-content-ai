-- Electro Content AI · Migración 024 · Fase D: API de la interfaz de gestión (2026-12-30)
-- Aprobado por Gustavo el 2026-12-30 10:34 ART. Arquitectura modular: toda la lógica de la interfaz (usuarios, sesiones,
-- permisos, auditoría y acciones) vive en funciones SQL. El workflow de n8n solo transporta pedidos y sirve la página;
-- una aplicación web independiente podría reemplazarlo llamando a las mismas funciones, sin rehacer agentes ni lógica.
-- Seguridad pedida por Gustavo: usuario y contraseña, HTTPS (n8n Cloud), protección contra intentos reiterados,
-- permisos validados del lado del servidor, protección contra solicitudes no autorizadas (token de sesión + token CSRF
-- + control de origen), registro de todas las acciones, aprobaciones atadas a la identidad y a la versión exacta, sin
-- credenciales expuestas, sin ejecutar workflows arbitrarios, lenguaje natural → propuestas validadas.
-- La interfaz NO se activa para uso habitual hasta que Gustavo apruebe las pruebas de seguridad.
-- Sin llaves dobles (ADR-004).
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA ecai;

-- 1. Usuarios, sesiones y auditoría ------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ecai.ui_usuarios (
  usuario          text PRIMARY KEY CHECK (usuario ~ '^[a-z0-9._-]{3,40}$'),
  nombre           text NOT NULL,
  persona          text NOT NULL,          -- identidad para aprobaciones (ecai.aprobadores.persona)
  rol              text NOT NULL CHECK (rol IN ('administrador','responsable_marketing','revisor_tecnico','colaborador','consulta')),
  password_hash    text,
  activo           boolean NOT NULL DEFAULT true,
  intentos_fallidos integer NOT NULL DEFAULT 0,
  bloqueado_hasta  timestamptz,
  activacion_hash  text,
  activacion_vence timestamptz,
  es_prueba        boolean NOT NULL DEFAULT false,
  creado_en        timestamptz NOT NULL DEFAULT now(),
  ultimo_acceso    timestamptz
);

CREATE TABLE IF NOT EXISTS ecai.ui_sesiones (
  token_hash   text PRIMARY KEY,
  csrf_hash    text NOT NULL,
  usuario      text NOT NULL REFERENCES ecai.ui_usuarios(usuario),
  ip           text,
  creada_en    timestamptz NOT NULL DEFAULT now(),
  vence_en     timestamptz NOT NULL,
  ultima_actividad timestamptz NOT NULL DEFAULT now(),
  cerrada_en   timestamptz
);

CREATE TABLE IF NOT EXISTS ecai.ui_eventos (
  id        bigserial PRIMARY KEY,
  en        timestamptz NOT NULL DEFAULT now(),
  usuario   text,
  accion    text NOT NULL,
  ok        boolean NOT NULL,
  codigo    text,
  detalle   jsonb NOT NULL DEFAULT '{}',
  ip        text,
  origen    text
);
CREATE INDEX IF NOT EXISTS ui_eventos_en ON ecai.ui_eventos (en DESC);
CREATE INDEX IF NOT EXISTS ui_eventos_ip ON ecai.ui_eventos (ip, en DESC);

CREATE TABLE IF NOT EXISTS ecai.ideas (
  id            bigserial PRIMARY KEY,
  texto         text NOT NULL CHECK (length(texto) BETWEEN 3 AND 2000),
  propuesta_por text NOT NULL,
  origen        text NOT NULL DEFAULT 'interfaz',
  estado        text NOT NULL DEFAULT 'nueva' CHECK (estado IN ('nueva','en_estudio','convertida','descartada')),
  detalle       jsonb NOT NULL DEFAULT '{}',
  creado_en     timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ecai.ui_instrucciones (
  id             bigserial PRIMARY KEY,
  usuario        text NOT NULL,
  texto          text NOT NULL CHECK (length(texto) BETWEEN 3 AND 2000),
  estado         text NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente','interpretada','aplicada','descartada','error')),
  interpretacion jsonb,
  validacion     jsonb,
  propuestas     jsonb,
  costo_usd      numeric(12,6),
  creado_en      timestamptz NOT NULL DEFAULT now(),
  actualizado_en timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION ecai.ui_hash(p text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT encode(ecai.digest(COALESCE(p, ''), 'sha256'), 'hex');
$$;

CREATE OR REPLACE FUNCTION ecai.ui_config() RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT '{"origen_permitido": "https://ernst.app.n8n.cloud", "sesion_horas": 8, "inactividad_minutos": 60,
           "max_intentos_usuario": 5, "bloqueo_minutos": 15, "max_fallos_ip_15min": 20, "max_acciones_10min": 150,
           "max_instrucciones_hora": 20, "password_min": 12, "activacion_horas": 48}'::jsonb;
$$;

CREATE OR REPLACE FUNCTION ecai.ui_evento(p_usuario text, p_accion text, p_ok boolean, p_codigo text, p_detalle jsonb, p_ip text, p_origen text)
RETURNS void LANGUAGE sql AS $$
  INSERT INTO ecai.ui_eventos (usuario, accion, ok, codigo, detalle, ip, origen)
  VALUES (p_usuario, left(p_accion, 60), p_ok, p_codigo, COALESCE(p_detalle, '{}'), left(p_ip, 80), left(p_origen, 200));
$$;

-- 2. Permisos por rol (validados siempre en el servidor) --------------------------------------------------------------
CREATE OR REPLACE FUNCTION ecai.ui_permisos(p_rol text) RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE p_rol
    WHEN 'administrador' THEN ARRAY['resumen','contenidos_listar','contenido_ver','parametros_ver','parametro_historial','aprendizajes_ver','costos_ver',
      'calendario_ver','ideas_listar','instrucciones_listar','idea_crear','instruccion_preparar','instruccion_aplicar','instruccion_descartar',
      'parametro_proponer','parametro_aprobar','parametro_rechazar','parametro_revertir','contenido_decidir','eventos_ver','cambiar_password','cerrar_sesion']
    WHEN 'responsable_marketing' THEN ARRAY['resumen','contenidos_listar','contenido_ver','parametros_ver','parametro_historial','aprendizajes_ver','costos_ver',
      'calendario_ver','ideas_listar','instrucciones_listar','idea_crear','instruccion_preparar','instruccion_aplicar','instruccion_descartar',
      'parametro_proponer','parametro_aprobar','parametro_rechazar','parametro_revertir','contenido_decidir','cambiar_password','cerrar_sesion']
    WHEN 'revisor_tecnico' THEN ARRAY['resumen','contenidos_listar','contenido_ver','parametros_ver','parametro_historial','aprendizajes_ver',
      'calendario_ver','ideas_listar','idea_crear','contenido_decidir','cambiar_password','cerrar_sesion']
    WHEN 'colaborador' THEN ARRAY['resumen','contenidos_listar','contenido_ver','parametros_ver','parametro_historial','aprendizajes_ver',
      'calendario_ver','ideas_listar','instrucciones_listar','idea_crear','instruccion_preparar','instruccion_aplicar','instruccion_descartar',
      'parametro_proponer','cambiar_password','cerrar_sesion']
    WHEN 'consulta' THEN ARRAY['resumen','contenidos_listar','contenido_ver','parametros_ver','parametro_historial','aprendizajes_ver','calendario_ver',
      'cambiar_password','cerrar_sesion']
    ELSE ARRAY[]::text[] END;
$$;

-- 3. Alta de usuarios (solo el dueño del schema: ecai_app no puede ejecutarla) ----------------------------------------
-- Devuelve un código de activación de un solo uso; la persona elige su contraseña al activar. Nadie más la conoce.
CREATE OR REPLACE FUNCTION ecai.ui_usuario_alta(p_usuario text, p_nombre text, p_persona text, p_rol text, p_es_prueba boolean DEFAULT false)
RETURNS text LANGUAGE plpgsql AS $$
DECLARE codigo text := encode(ecai.gen_random_bytes(18), 'hex');
BEGIN
  INSERT INTO ecai.ui_usuarios (usuario, nombre, persona, rol, activacion_hash, activacion_vence, es_prueba)
  VALUES (p_usuario, p_nombre, p_persona, p_rol, ecai.ui_hash(codigo), now() + make_interval(hours => (ecai.ui_config()->>'activacion_horas')::int), p_es_prueba)
  ON CONFLICT (usuario) DO UPDATE SET nombre = EXCLUDED.nombre, persona = EXCLUDED.persona, rol = EXCLUDED.rol, activo = true,
    activacion_hash = EXCLUDED.activacion_hash, activacion_vence = EXCLUDED.activacion_vence, intentos_fallidos = 0, bloqueado_hasta = NULL;
  RETURN codigo;
END $$;

-- Fallos recientes desde una IP (protección contra intentos reiterados aunque cambien el usuario).
CREATE OR REPLACE FUNCTION ecai.ui_ip_bloqueada(p_ip text) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT count(*) >= (ecai.ui_config()->>'max_fallos_ip_15min')::int FROM ecai.ui_eventos
   WHERE ip = p_ip AND NOT ok AND accion IN ('login','activar') AND en > now() - interval '15 minutes';
$$;

CREATE OR REPLACE FUNCTION ecai.ui_activar(p_usuario text, p_codigo text, p_password text, p_ip text, p_origen text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
DECLARE u ecai.ui_usuarios%ROWTYPE; cfg jsonb := ecai.ui_config();
BEGIN
  IF p_origen IS DISTINCT FROM cfg->>'origen_permitido' THEN
    PERFORM ecai.ui_evento(p_usuario, 'activar', false, 'origen', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'origen', 'error', 'Solicitud no autorizada');
  END IF;
  IF ecai.ui_ip_bloqueada(p_ip) THEN
    PERFORM ecai.ui_evento(p_usuario, 'activar', false, 'ip_bloqueada', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'bloqueado', 'error', 'Demasiados intentos. Probá de nuevo en 15 minutos.');
  END IF;
  SELECT * INTO u FROM ecai.ui_usuarios WHERE usuario = lower(p_usuario) AND activo;
  IF NOT FOUND OR u.activacion_hash IS NULL OR u.activacion_vence < now() OR u.activacion_hash <> ecai.ui_hash(p_codigo) THEN
    PERFORM ecai.ui_evento(lower(p_usuario), 'activar', false, 'codigo_invalido', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'invalido', 'error', 'Código de activación inválido o vencido');
  END IF;
  IF length(COALESCE(p_password, '')) < (cfg->>'password_min')::int OR p_password ~* u.usuario THEN
    RETURN jsonb_build_object('ok', false, 'codigo', 'password_debil', 'error', 'La contraseña debe tener al menos 12 caracteres y no contener el usuario');
  END IF;
  UPDATE ecai.ui_usuarios SET password_hash = ecai.crypt(p_password, ecai.gen_salt('bf', 10)), activacion_hash = NULL, activacion_vence = NULL,
         intentos_fallidos = 0, bloqueado_hasta = NULL WHERE usuario = u.usuario;
  PERFORM ecai.ui_evento(u.usuario, 'activar', true, NULL, '{}', p_ip, p_origen);
  RETURN jsonb_build_object('ok', true);
END $$;

CREATE OR REPLACE FUNCTION ecai.ui_login(p_usuario text, p_password text, p_ip text, p_origen text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
DECLARE u ecai.ui_usuarios%ROWTYPE; cfg jsonb := ecai.ui_config(); tok text; csrf text; usr text := lower(COALESCE(p_usuario, ''));
BEGIN
  IF p_origen IS DISTINCT FROM cfg->>'origen_permitido' THEN
    PERFORM ecai.ui_evento(usr, 'login', false, 'origen', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'origen', 'error', 'Solicitud no autorizada');
  END IF;
  IF ecai.ui_ip_bloqueada(p_ip) THEN
    PERFORM ecai.ui_evento(usr, 'login', false, 'ip_bloqueada', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'bloqueado', 'error', 'Demasiados intentos. Probá de nuevo en 15 minutos.');
  END IF;
  SELECT * INTO u FROM ecai.ui_usuarios WHERE usuario = usr;
  IF FOUND AND u.bloqueado_hasta > now() THEN
    PERFORM ecai.ui_evento(usr, 'login', false, 'usuario_bloqueado', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'bloqueado', 'error', 'Demasiados intentos. Probá de nuevo en 15 minutos.');
  END IF;
  IF NOT FOUND OR NOT u.activo OR u.password_hash IS NULL OR u.password_hash <> ecai.crypt(COALESCE(p_password, ''), u.password_hash) THEN
    IF FOUND THEN
      UPDATE ecai.ui_usuarios SET intentos_fallidos = intentos_fallidos + 1,
             bloqueado_hasta = CASE WHEN intentos_fallidos + 1 >= (cfg->>'max_intentos_usuario')::int
                                    THEN now() + make_interval(mins => (cfg->>'bloqueo_minutos')::int) END
       WHERE usuario = usr;
    END IF;
    PERFORM ecai.ui_evento(usr, 'login', false, 'credenciales', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'credenciales', 'error', 'Usuario o contraseña incorrectos');
  END IF;
  tok := encode(ecai.gen_random_bytes(32), 'hex'); csrf := encode(ecai.gen_random_bytes(32), 'hex');
  INSERT INTO ecai.ui_sesiones (token_hash, csrf_hash, usuario, ip, vence_en)
  VALUES (ecai.ui_hash(tok), ecai.ui_hash(csrf), usr, left(p_ip, 80), now() + make_interval(hours => (cfg->>'sesion_horas')::int));
  UPDATE ecai.ui_usuarios SET intentos_fallidos = 0, bloqueado_hasta = NULL, ultimo_acceso = now() WHERE usuario = usr;
  PERFORM ecai.ui_evento(usr, 'login', true, NULL, '{}', p_ip, p_origen);
  RETURN jsonb_build_object('ok', true, 'token', tok, 'csrf', csrf,
    'usuario', jsonb_build_object('usuario', u.usuario, 'nombre', u.nombre, 'rol', u.rol, 'permisos', to_jsonb(ecai.ui_permisos(u.rol))));
END $$;

-- 4. Acciones -----------------------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION ecai.ui_resumen() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'presupuesto', ecai.presupuesto_estado(NULL),
    'parametros_propuestos', (SELECT count(*) FROM ecai.parametros_estrategia WHERE estado = 'propuesto'),
    'contenidos_por_estado', (SELECT COALESCE(jsonb_object_agg(estado, n), '{}') FROM (SELECT estado, count(*) n FROM ecai.contenidos WHERE tipo = 'borrador' GROUP BY 1) s),
    'derivados_sin_resolver', (SELECT count(*) FROM ecai.contenidos WHERE derivacion IS NOT NULL AND NOT COALESCE((derivacion->>'resuelta')::boolean, false)),
    'instrucciones_por_revisar', (SELECT count(*) FROM ecai.ui_instrucciones WHERE estado = 'interpretada'),
    'ideas_nuevas', (SELECT count(*) FROM ecai.ideas WHERE estado = 'nueva'),
    'revisor_tecnico_designado', EXISTS (SELECT 1 FROM ecai.aprobadores WHERE rol = 'revisor_tecnico' AND activo),
    'modo_prueba', ecai.modo_prueba(),
    'costo_ia_mes_usd', (ecai.presupuesto_estado(NULL)->>'gastado_mes_usd')::numeric,
    'ejecuciones_n8n_mes', (SELECT COALESCE(sum(ejecuciones_n8n), 0) FROM ecai.v_consumo_plataforma WHERE dia >= date_trunc('month', CURRENT_DATE)),
    'avisos', to_jsonb(ARRAY_REMOVE(ARRAY[
       CASE WHEN NOT EXISTS (SELECT 1 FROM ecai.aprobadores WHERE rol = 'revisor_tecnico' AND activo)
            THEN 'No hay responsable de revisión técnica designado: los contenidos que la requieren no se pueden aprobar para publicar.' END,
       'Modo prueba: nada se envía ni se publica.'], NULL)));
$$;

CREATE OR REPLACE FUNCTION ecai.ui_contenidos_listar() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', c.id, 'tema', c.tema, 'encargo', c.encargo, 'publico', c.publico, 'estado', c.estado,
     'lote', c.lote, 'version', v.version, 'hash', v.hash, 'creado_en', v.creado_en, 'asunto', v.cuerpo->'email'->>'asunto',
     'derivado', c.derivacion IS NOT NULL AND NOT COALESCE((c.derivacion->>'resuelta')::boolean, false),
     'con_parametros_propuestos', COALESCE(v.parametros_version ILIKE '%propuesto%', false),
     'requiere_revision_tecnica', c.requiere_revision_tecnica,
     'revision_tecnica', (SELECT r.veredicto FROM ecai.contenido_revisiones r WHERE r.contenido_id = c.id AND r.version = v.version AND r.tipo IN ('revision_tecnica','revision') ORDER BY r.id DESC LIMIT 1),
     'revision_editorial', (SELECT jsonb_build_object('veredicto', r.veredicto, 'puntaje', r.puntaje) FROM ecai.contenido_revisiones r WHERE r.contenido_id = c.id AND r.version = v.version AND r.tipo = 'revision_editorial' ORDER BY r.id DESC LIMIT 1),
     'costo_usd', (SELECT round(COALESCE(sum(costo_usd), 0), 4) FROM ecai.contenido_versiones x WHERE x.contenido_id = c.id)) ORDER BY c.id DESC), '[]')
  FROM ecai.contenidos c JOIN LATERAL (SELECT * FROM ecai.contenido_versiones x WHERE x.contenido_id = c.id ORDER BY version DESC LIMIT 1) v ON true
  WHERE c.tipo = 'borrador';
$$;

CREATE OR REPLACE FUNCTION ecai.ui_contenido_ver(p_id bigint, p_version integer DEFAULT NULL) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH c AS (SELECT * FROM ecai.contenidos WHERE id = p_id AND tipo = 'borrador'),
       v AS (SELECT * FROM ecai.contenido_versiones WHERE contenido_id = p_id
              AND version = COALESCE(p_version, (SELECT max(version) FROM ecai.contenido_versiones WHERE contenido_id = p_id)))
  SELECT jsonb_build_object('id', c.id, 'tema', c.tema, 'encargo', c.encargo, 'estado', c.estado, 'derivacion', c.derivacion, 'ciclo', c.ciclo,
    'requiere_revision_tecnica', c.requiere_revision_tecnica,
    'version', v.version, 'hash', v.hash, 'cuerpo', v.cuerpo, 'parametros_version', v.parametros_version, 'creado_por', v.creado_por, 'modelo', v.modelo,
    'creado_en', v.creado_en, 'es_ultima', v.version = (SELECT max(version) FROM ecai.contenido_versiones WHERE contenido_id = p_id),
    'versiones', (SELECT jsonb_agg(jsonb_build_object('version', x.version, 'creado_por', x.creado_por, 'creado_en', x.creado_en) ORDER BY x.version) FROM ecai.contenido_versiones x WHERE x.contenido_id = p_id),
    'revisiones', (SELECT jsonb_agg(jsonb_build_object('tipo', r.tipo, 'veredicto', r.veredicto, 'puntaje', r.puntaje, 'hallazgos', r.hallazgos, 'resumen', r.detalle->'resumen',
                    'puntajes', r.detalle->'puntajes', 'ajuste_al_encargo', r.detalle->'ajuste_al_encargo', 'ronda', r.detalle->'ronda') ORDER BY r.id)
                   FROM ecai.contenido_revisiones r WHERE r.contenido_id = p_id AND r.version = v.version),
    'aprobaciones', (SELECT jsonb_agg(jsonb_build_object('decision', a.decision, 'rol', a.rol, 'por', a.decidido_por, 'en', a.decidido_en, 'version', a.version,
                      'hash', a.hash_contenido, 'comentario', a.comentario, 'invalidada', a.invalidada_en IS NOT NULL) ORDER BY a.id)
                     FROM ecai.aprobaciones a WHERE a.objeto_tipo = 'contenido' AND a.objeto_id = p_id::text))
  FROM c, v;
$$;

CREATE OR REPLACE FUNCTION ecai.ui_parametros_ver() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'restricciones_inviolables', ecai.restricciones_inviolables(),
    'parametros', (SELECT jsonb_agg(jsonb_build_object('clave', k.clave, 'nombre', k.nombre, 'grupo', k.grupo, 'clase', k.clase, 'usado_por', k.usado_por,
        'pedido_17', k.pedido_17, 'descripcion', k.descripcion,
        'versiones', (SELECT jsonb_agg(jsonb_build_object('version', p.version, 'estado', p.estado, 'alcance', p.alcance, 'desde', p.vigente_desde,
                         'hasta', p.vigente_hasta, 'campana', p.campana, 'valor', p.valor, 'motivo', p.motivo, 'propuesto_por', p.propuesto_por,
                         'aprobado_por', p.aprobado_por, 'aprobado_en', p.aprobado_en, 'creado_en', p.creado_en) ORDER BY p.version DESC)
                      FROM ecai.parametros_estrategia p WHERE p.clave = k.clave)) ORDER BY k.grupo, k.clave)
      FROM ecai.parametros_catalogo k));
$$;

CREATE OR REPLACE FUNCTION ecai.ui_aprendizajes() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', id, 'tipo', tipo, 'naturaleza', naturaleza, 'clave', clave, 'contenido', contenido,
     'confianza', nivel_confianza, 'uso', uso, 'fuente', fuente_conocimiento, 'estado', estado, 'creado_en', creado_en) ORDER BY naturaleza, tipo, id), '[]')
  FROM ecai.memoria WHERE estado <> 'retirada';
$$;

CREATE OR REPLACE FUNCTION ecai.ui_costos() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'presupuesto', ecai.presupuesto_estado(NULL),
    'ia_por_modelo_mes', (SELECT COALESCE(jsonb_agg(jsonb_build_object('modelo', modelo, 'usd', usd, 'llamadas', n) ORDER BY usd DESC), '[]') FROM
        (SELECT modelo, round(sum(costo_usd), 4) usd, count(*) n FROM ecai.consumo_ia WHERE creado_en >= date_trunc('month', now()) GROUP BY 1) s),
    'ia_por_agente_mes', (SELECT COALESCE(jsonb_agg(jsonb_build_object('agente', rol, 'usd', usd, 'llamadas', n) ORDER BY usd DESC), '[]') FROM
        (SELECT COALESCE(rol_modelo, componente) rol, round(sum(costo_usd), 4) usd, count(*) n FROM ecai.consumo_ia WHERE creado_en >= date_trunc('month', now()) GROUP BY 1) s),
    'ia_por_workflow_mes', (SELECT COALESCE(jsonb_agg(jsonb_build_object('workflow', workflow, 'usd', usd, 'llamadas', n) ORDER BY usd DESC), '[]') FROM
        (SELECT workflow, round(sum(costo_usd), 4) usd, count(*) n FROM ecai.consumo_ia WHERE creado_en >= date_trunc('month', now()) GROUP BY 1) s),
    'n8n_por_workflow_30_dias', (SELECT COALESCE(jsonb_agg(jsonb_build_object('workflow', workflow, 'ejecuciones', n, 'con_error', e) ORDER BY n DESC), '[]') FROM
        (SELECT workflow, sum(ejecuciones_n8n) n, sum(con_error) e FROM ecai.v_consumo_plataforma WHERE dia >= CURRENT_DATE - 30 GROUP BY 1) s),
    'interfaz_30_dias', (SELECT jsonb_build_object('pedidos', count(*), 'con_ia', count(*) FILTER (WHERE accion = 'instruccion_interpretar'))
                         FROM ecai.ui_eventos WHERE en >= now() - interval '30 days'),
    'neon', ecai.neon_impacto());
$$;

CREATE OR REPLACE FUNCTION ecai.ui_calendario() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object('nota', 'El calendario editorial real lo completa el planificador (Fase E). Por ahora muestra los contenidos de prueba por fecha.',
    'items', (SELECT COALESCE(jsonb_agg(jsonb_build_object('id', c.id, 'fecha', COALESCE(c.encargo->>'fecha', to_char(c.creado_en, 'YYYY-MM-DD')),
       'seccion', c.encargo->>'seccion', 'publico', COALESCE(c.encargo->>'publico', c.publico), 'estado', c.estado, 'tema', c.tema)
       ORDER BY COALESCE(c.encargo->>'fecha', to_char(c.creado_en, 'YYYY-MM-DD'))), '[]') FROM ecai.contenidos c WHERE c.tipo = 'borrador'));
$$;

-- Validación de una interpretación en lenguaje natural: solo cambios de parámetros del catálogo, con valores que pasan
-- parametro_validar, e ideas de contenido. Nada se ejecuta: todo queda como propuesta.
CREATE OR REPLACE FUNCTION ecai.ui_interpretacion_validar(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE c jsonb; i int := 0; res jsonb := '[]'; err text;
BEGIN
  FOR c IN SELECT * FROM jsonb_array_elements(COALESCE(p->'cambios', '[]')) LOOP
    i := i + 1; err := NULL;
    BEGIN
      IF c->>'alcance' NOT IN ('global','temporal','campana') THEN RAISE EXCEPTION 'alcance inválido'; END IF;
      IF c->>'alcance' = 'temporal' AND (NULLIF(c->>'desde', '') IS NULL OR NULLIF(c->>'hasta', '') IS NULL) THEN RAISE EXCEPTION 'un cambio temporal necesita fechas desde y hasta'; END IF;
      IF c->>'alcance' = 'campana' AND NULLIF(c->>'campana', '') IS NULL THEN RAISE EXCEPTION 'un cambio de campaña necesita el nombre de la campaña'; END IF;
      PERFORM ecai.parametro_validar(c->>'clave', c->'valor_nuevo');
    EXCEPTION WHEN OTHERS THEN err := SQLERRM;
    END;
    res := res || jsonb_build_array(jsonb_build_object('n', i, 'clave', c->>'clave', 'valido', err IS NULL, 'error', err));
  END LOOP;
  RETURN jsonb_build_object('cambios', res, 'ideas', jsonb_array_length(COALESCE(p->'ideas', '[]')));
END $$;

-- Solo la llama el workflow después del intérprete (no está en el despachador: el navegador no puede invocarla).
CREATE OR REPLACE FUNCTION ecai.ui_instruccion_guardar(p_id bigint, p_interpretacion jsonb, p_costo numeric) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
DECLARE val jsonb;
BEGIN
  IF p_interpretacion IS NULL OR jsonb_typeof(p_interpretacion) <> 'object' THEN
    UPDATE ecai.ui_instrucciones SET estado = 'error', interpretacion = p_interpretacion, costo_usd = p_costo, actualizado_en = now() WHERE id = p_id AND estado = 'pendiente';
    RETURN jsonb_build_object('ok', false, 'error', 'No se pudo interpretar la instrucción');
  END IF;
  val := ecai.ui_interpretacion_validar(p_interpretacion);
  UPDATE ecai.ui_instrucciones SET estado = 'interpretada', interpretacion = p_interpretacion, validacion = val, costo_usd = p_costo, actualizado_en = now()
   WHERE id = p_id AND estado = 'pendiente';
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'Instrucción inexistente o ya procesada'); END IF;
  RETURN jsonb_build_object('ok', true, 'datos', (SELECT to_jsonb(x) FROM ecai.ui_instrucciones x WHERE id = p_id));
END $$;

-- 5. Despachador único: sesión, CSRF, origen, ritmo, permisos, auditoría ----------------------------------------------
CREATE OR REPLACE FUNCTION ecai.api(p_token text, p_csrf text, p_accion text, p_datos jsonb, p_ip text, p_origen text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
DECLARE cfg jsonb := ecai.ui_config(); s ecai.ui_sesiones%ROWTYPE; u ecai.ui_usuarios%ROWTYPE; d jsonb := COALESCE(p_datos, '{}');
  r jsonb; v int; rol_aprob text; n int; sel int[]; c jsonb; props jsonb := '[]'; ins ecai.ui_instrucciones%ROWTYPE; acc text := left(COALESCE(p_accion, ''), 60);
BEGIN
  IF p_origen IS DISTINCT FROM cfg->>'origen_permitido' THEN
    PERFORM ecai.ui_evento(NULL, acc, false, 'origen', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'origen', 'error', 'Solicitud no autorizada');
  END IF;
  SELECT * INTO s FROM ecai.ui_sesiones WHERE token_hash = ecai.ui_hash(p_token) AND cerrada_en IS NULL;
  IF NOT FOUND OR s.vence_en < now() OR s.ultima_actividad < now() - make_interval(mins => (cfg->>'inactividad_minutos')::int) THEN
    PERFORM ecai.ui_evento(s.usuario, acc, false, 'sesion', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'sesion', 'error', 'La sesión venció. Ingresá de nuevo.');
  END IF;
  IF s.csrf_hash <> ecai.ui_hash(p_csrf) THEN
    PERFORM ecai.ui_evento(s.usuario, acc, false, 'csrf', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'csrf', 'error', 'Solicitud no autorizada');
  END IF;
  SELECT * INTO u FROM ecai.ui_usuarios WHERE usuario = s.usuario AND activo;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'codigo', 'sesion', 'error', 'Usuario inactivo'); END IF;
  SELECT count(*) INTO n FROM ecai.ui_eventos WHERE usuario = u.usuario AND en > now() - interval '10 minutes';
  IF n >= (cfg->>'max_acciones_10min')::int THEN
    PERFORM ecai.ui_evento(u.usuario, acc, false, 'ritmo', '{}', p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'ritmo', 'error', 'Demasiadas acciones seguidas. Esperá unos minutos.');
  END IF;
  IF NOT acc = ANY (ecai.ui_permisos(u.rol)) THEN
    PERFORM ecai.ui_evento(u.usuario, acc, false, 'permiso', jsonb_build_object('rol', u.rol), p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'permiso', 'error', 'Tu rol no permite esta acción');
  END IF;
  UPDATE ecai.ui_sesiones SET ultima_actividad = now() WHERE token_hash = s.token_hash;
  rol_aprob := CASE u.rol WHEN 'revisor_tecnico' THEN 'revisor_tecnico' ELSE 'aprobador' END;

  BEGIN
    CASE acc
    WHEN 'resumen' THEN r := ecai.ui_resumen() || jsonb_build_object('usuario', jsonb_build_object('usuario', u.usuario, 'nombre', u.nombre, 'rol', u.rol, 'permisos', to_jsonb(ecai.ui_permisos(u.rol))));
    WHEN 'contenidos_listar' THEN r := ecai.ui_contenidos_listar();
    WHEN 'contenido_ver' THEN r := ecai.ui_contenido_ver((d->>'id')::bigint, NULLIF(d->>'version', '')::int);
    WHEN 'parametros_ver' THEN r := ecai.ui_parametros_ver();
    WHEN 'parametro_historial' THEN r := (SELECT jsonb_agg(to_jsonb(p) ORDER BY version DESC) FROM ecai.parametros_estrategia p WHERE clave = d->>'clave');
    WHEN 'aprendizajes_ver' THEN r := ecai.ui_aprendizajes();
    WHEN 'costos_ver' THEN r := ecai.ui_costos();
    WHEN 'calendario_ver' THEN r := ecai.ui_calendario();
    WHEN 'ideas_listar' THEN r := (SELECT COALESCE(jsonb_agg(to_jsonb(i) ORDER BY id DESC), '[]') FROM (SELECT * FROM ecai.ideas ORDER BY id DESC LIMIT 200) i);
    WHEN 'instrucciones_listar' THEN r := (SELECT COALESCE(jsonb_agg(to_jsonb(i) ORDER BY id DESC), '[]') FROM (SELECT * FROM ecai.ui_instrucciones ORDER BY id DESC LIMIT 100) i);
    WHEN 'eventos_ver' THEN r := (SELECT COALESCE(jsonb_agg(to_jsonb(e) ORDER BY id DESC), '[]') FROM (SELECT * FROM ecai.ui_eventos ORDER BY id DESC LIMIT 200) e);
    WHEN 'idea_crear' THEN
      INSERT INTO ecai.ideas (texto, propuesta_por) VALUES (left(trim(d->>'texto'), 2000), u.persona) RETURNING jsonb_build_object('id', id) INTO r;
    WHEN 'instruccion_preparar' THEN
      SELECT count(*) INTO n FROM ecai.ui_instrucciones WHERE usuario = u.usuario AND creado_en > now() - interval '1 hour';
      IF n >= (cfg->>'max_instrucciones_hora')::int THEN RAISE EXCEPTION 'Llegaste al máximo de instrucciones por hora' USING ERRCODE = 'check_violation'; END IF;
      IF (ecai.presupuesto_estado(NULL)->>'bloqueado')::boolean THEN RAISE EXCEPTION 'El presupuesto de IA está bloqueado' USING ERRCODE = 'check_violation'; END IF;
      INSERT INTO ecai.ui_instrucciones (usuario, texto) VALUES (u.usuario, left(trim(d->>'texto'), 2000)) RETURNING * INTO ins;
      r := jsonb_build_object('instruccion_id', ins.id, 'texto', ins.texto,
        'catalogo', (SELECT jsonb_agg(jsonb_build_object('clave', k.clave, 'nombre', k.nombre, 'descripcion', k.descripcion,
                       'valor_actual', ecai.parametros_vigentes(CURRENT_DATE, NULL, true)->k.clave->'valor')) FROM ecai.parametros_catalogo k WHERE k.clave <> 'editorial.secciones_identidad'),
        'restricciones_inviolables', ecai.restricciones_inviolables(), 'hoy', CURRENT_DATE);
    WHEN 'instruccion_aplicar' THEN
      SELECT * INTO ins FROM ecai.ui_instrucciones WHERE id = (d->>'instruccion_id')::bigint AND estado = 'interpretada';
      IF NOT FOUND THEN RAISE EXCEPTION 'Instrucción inexistente o ya aplicada' USING ERRCODE = 'check_violation'; END IF;
      sel := COALESCE(ARRAY(SELECT jsonb_array_elements_text(d->'seleccion')::int), ARRAY[]::int[]);
      n := 0;
      FOR c IN SELECT * FROM jsonb_array_elements(COALESCE(ins.interpretacion->'cambios', '[]')) LOOP
        n := n + 1;
        CONTINUE WHEN NOT n = ANY (sel);
        v := ecai.parametro_proponer(c->>'clave', c->'valor_nuevo', u.persona || ' (instrucción ' || ins.id || ')', left(COALESCE(c->>'resumen', ins.texto), 500),
               COALESCE((SELECT clase FROM ecai.parametros_catalogo WHERE clave = c->>'clave'), 'estrategico'), c->>'alcance',
               NULLIF(c->>'desde', '')::date, NULLIF(c->>'hasta', '')::date, NULLIF(c->>'campana', ''));
        props := props || jsonb_build_array(jsonb_build_object('clave', c->>'clave', 'version', v));
      END LOOP;
      FOR c IN SELECT * FROM jsonb_array_elements(COALESCE(ins.interpretacion->'ideas', '[]')) LOOP
        IF COALESCE((d->>'incluir_ideas')::boolean, true) THEN
          INSERT INTO ecai.ideas (texto, propuesta_por, origen, detalle) VALUES (left(COALESCE(c->>'texto', c::text), 2000), u.persona, 'instruccion ' || ins.id, c);
          props := props || jsonb_build_array(jsonb_build_object('idea', left(c->>'texto', 80)));
        END IF;
      END LOOP;
      UPDATE ecai.ui_instrucciones SET estado = 'aplicada', propuestas = props, actualizado_en = now() WHERE id = ins.id;
      r := jsonb_build_object('propuestas', props, 'nota', 'Quedaron como propuestas: se aplican recién cuando un aprobador las apruebe.');
    WHEN 'instruccion_descartar' THEN
      UPDATE ecai.ui_instrucciones SET estado = 'descartada', actualizado_en = now() WHERE id = (d->>'instruccion_id')::bigint AND estado IN ('interpretada','pendiente','error');
      r := jsonb_build_object('descartada', FOUND);
    WHEN 'parametro_proponer' THEN
      v := ecai.parametro_proponer(d->>'clave', d->'valor', u.persona, left(d->>'motivo', 500),
             COALESCE((SELECT clase FROM ecai.parametros_catalogo WHERE clave = d->>'clave'), 'estrategico'), COALESCE(d->>'alcance', 'global'),
             NULLIF(d->>'desde', '')::date, NULLIF(d->>'hasta', '')::date, NULLIF(d->>'campana', ''));
      r := jsonb_build_object('clave', d->>'clave', 'version', v, 'estado', 'propuesto');
    WHEN 'parametro_aprobar' THEN r := ecai.parametro_aprobar(d->>'clave', (d->>'version')::int, u.persona);
    WHEN 'parametro_rechazar' THEN r := ecai.parametro_rechazar(d->>'clave', (d->>'version')::int, u.persona, left(d->>'motivo', 500));
    WHEN 'parametro_revertir' THEN
      v := ecai.parametro_revertir(d->>'clave', (d->>'a_version')::int, u.persona);
      r := jsonb_build_object('clave', d->>'clave', 'version', v, 'estado', 'propuesto', 'nota', 'La reversión queda propuesta hasta que se apruebe.');
    WHEN 'contenido_decidir' THEN
      r := ecai.contenido_decidir((d->>'contenido_id')::bigint, (d->>'version')::int, d->>'hash', u.persona, rol_aprob, d->>'decision', left(d->>'comentario', 1000));
    WHEN 'cambiar_password' THEN
      IF u.password_hash <> ecai.crypt(COALESCE(d->>'actual', ''), u.password_hash) THEN RAISE EXCEPTION 'La contraseña actual no es correcta' USING ERRCODE = 'check_violation'; END IF;
      IF length(COALESCE(d->>'nueva', '')) < (cfg->>'password_min')::int THEN RAISE EXCEPTION 'La contraseña nueva debe tener al menos 12 caracteres' USING ERRCODE = 'check_violation'; END IF;
      UPDATE ecai.ui_usuarios SET password_hash = ecai.crypt(d->>'nueva', ecai.gen_salt('bf', 10)) WHERE usuario = u.usuario;
      UPDATE ecai.ui_sesiones SET cerrada_en = now() WHERE usuario = u.usuario AND token_hash <> s.token_hash AND cerrada_en IS NULL;
      r := jsonb_build_object('cambiada', true);
    WHEN 'cerrar_sesion' THEN
      UPDATE ecai.ui_sesiones SET cerrada_en = now() WHERE token_hash = s.token_hash; r := jsonb_build_object('cerrada', true);
    ELSE RAISE EXCEPTION 'Acción desconocida' USING ERRCODE = 'check_violation';
    END CASE;
  EXCEPTION
    WHEN check_violation OR insufficient_privilege OR raise_exception THEN
      PERFORM ecai.ui_evento(u.usuario, acc, false, 'regla', jsonb_build_object('mensaje', left(SQLERRM, 300), 'datos', d - 'actual' - 'nueva'), p_ip, p_origen);
      RETURN jsonb_build_object('ok', false, 'codigo', 'regla', 'error', SQLERRM);
    WHEN OTHERS THEN
      PERFORM ecai.ui_evento(u.usuario, acc, false, 'error', jsonb_build_object('sqlstate', SQLSTATE), p_ip, p_origen);
      RETURN jsonb_build_object('ok', false, 'codigo', 'error', 'error', 'No se pudo completar la acción (código ' || SQLSTATE || ')');
  END;
  PERFORM ecai.ui_evento(u.usuario, acc, true, NULL,
    CASE WHEN acc IN ('resumen','contenidos_listar','parametros_ver','aprendizajes_ver','costos_ver','calendario_ver','ideas_listar','instrucciones_listar','eventos_ver')
         THEN '{}'::jsonb ELSE d - 'actual' - 'nueva' END, p_ip, p_origen);
  RETURN jsonb_build_object('ok', true, 'datos', r);
END $$;

-- neon_impacto: tope de 300 s por ejecución (n8n Cloud corta a los 5 min; hay registros viejos cerrados días después).
CREATE OR REPLACE FUNCTION ecai.neon_impacto() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'tamano_schema_ecai_mb', round((SELECT sum(pg_total_relation_size(c.oid)) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                                    WHERE n.nspname = 'ecai' AND c.relkind IN ('r','m','i','t'))::numeric / 1048576, 2),
    'tablas_mayores', (SELECT jsonb_agg(jsonb_build_object('tabla', relname, 'mb', round(pg_total_relation_size(c.oid)::numeric / 1048576, 2)) ORDER BY pg_total_relation_size(c.oid) DESC)
                       FROM (SELECT c.oid, c.relname FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                             WHERE n.nspname = 'ecai' AND c.relkind = 'r' ORDER BY pg_total_relation_size(c.oid) DESC LIMIT 5) c),
    'ejecuciones_ultimos_30_dias', (SELECT count(*) FROM ecai.ejecuciones WHERE iniciada_en >= now() - interval '30 days'),
    'segundos_de_ejecucion_30_dias', (SELECT round(COALESCE(sum(LEAST(EXTRACT(epoch FROM (finalizada_en - iniciada_en)), 300)), 0)::numeric, 0)
                                      FROM ecai.ejecuciones WHERE iniciada_en >= now() - interval '30 days' AND finalizada_en IS NOT NULL),
    'pedidos_interfaz_30_dias', (SELECT count(*) FROM ecai.ui_eventos WHERE en >= now() - interval '30 days'),
    'nota', 'estimación: cada ejecución de ECAI y cada pedido de la interfaz hacen pocas consultas cortas a Neon; el cómputo se aproxima por el tiempo de ejecución');
$$;

-- 6. Prompt del intérprete de instrucciones ---------------------------------------------------------------------------
DO $pr$
DECLARE ab text := repeat(chr(123), 2); ce text := repeat(chr(125), 2);
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'interprete.instruccion') THEN RETURN; END IF;
  PERFORM ecai.prompt_publicar('interprete.instruccion', 'planificador',
    'Sos el intérprete de instrucciones de Electro Content AI (Electro Misiones). Convertís lo que escribe una persona en lenguaje natural en PROPUESTAS estructuradas: cambios de parámetros del catálogo o ideas de contenido. No ejecutás nada, no escribís código ni consultas, no inventás claves fuera del catálogo y nunca proponés algo que contradiga las restricciones inviolables (si la persona lo pide, lo explicás en "no_aplicable"). Cada cambio trae el valor nuevo COMPLETO del parámetro (partí del valor actual y modificá solo lo pedido). Si la instrucción tiene fechas, usá alcance temporal con desde y hasta (formato AAAA-MM-DD, tomando como referencia la fecha de hoy); si menciona una campaña, alcance campaña. Si es ambigua, proponé la lectura más probable y explicala. Escribís en español rioplatense. Respondé solo con JSON.',
    replace(replace('Fecha de hoy: [[hoy]]
Instrucción de la persona:
[[texto]]
Catálogo de parámetros con su valor actual:
[[catalogo]]
Restricciones inviolables:
[[restricciones]]

Devolvé este JSON:
{"entendi": "en una o dos frases, qué pidió la persona",
 "cambios": [{"clave": "clave del catálogo", "alcance": "global | temporal | campana", "desde": "AAAA-MM-DD o vacío", "hasta": "AAAA-MM-DD o vacío", "campana": "nombre o vacío",
              "resumen": "qué cambia, en lenguaje simple", "antes": "el valor actual relevante, en palabras", "despues": "el valor nuevo, en palabras", "valor_nuevo": el objeto JSON completo del parámetro}],
 "ideas": [{"texto": "idea de contenido o de capacitación, si la instrucción la trae", "seccion_sugerida": "código o vacío", "publico_sugerido": "código o vacío"}],
 "no_aplicable": ["lo que no se puede hacer y por qué"],
 "preguntas": ["dudas que convendría aclarar, si las hay"]}', '[[', ab), ']]', ce),
    '["hoy","texto","catalogo","restricciones"]', 'v1 Fase D: lenguaje natural → propuestas estructuradas y validadas');
END $pr$;

-- 7. Permisos de la base: la app usa el despachador; no puede dar de alta usuarios ni tocar la auditoría --------------
-- Las tablas de la interfaz solo se tocan a través de las funciones SECURITY DEFINER (login, activar, api, guardar
-- instrucción): ecai_app no puede leer hashes, cambiar roles ni borrar o editar la auditoría.
REVOKE ALL ON ecai.ui_usuarios, ecai.ui_sesiones, ecai.ui_eventos, ecai.ui_instrucciones, ecai.ideas FROM ecai_rw, PUBLIC;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA ecai TO ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
REVOKE EXECUTE ON FUNCTION ecai.ui_usuario_alta(text, text, text, text, boolean) FROM ecai_rw, PUBLIC;
REVOKE EXECUTE ON FUNCTION ecai.ui_evento(text, text, boolean, text, jsonb, text, text) FROM ecai_rw, PUBLIC;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('024', 'Fase D: API de la interfaz (usuarios, sesiones, permisos, auditoría, despachador, intérprete)')
ON CONFLICT (version) DO NOTHING;
COMMIT;
