-- Electro Content AI · Migración 007 · Catálogo de modelos permitidos y consumo detallado
-- Decisiones de Gustavo (2026-12-21): gpt-6-luna, gpt-6.1-terra y gpt-6.2-sol permitidos; gpt-6.3-astra bloqueado;
-- evaluar gpt-5.4-mini y gpt-5.4-nano para clasificación y extracción. Nunca se reemplaza un modelo por otro más caro ante un error.
-- Precios verificados el 2026-12-21 en developers.openai.com (tier estándar, contexto corto, USD por millón de tokens).
BEGIN;
CREATE TABLE IF NOT EXISTS ecai.modelos_catalogo (
  modelo           text PRIMARY KEY,
  proveedor        text NOT NULL DEFAULT 'openai',
  estado           text NOT NULL CHECK (estado IN ('permitido','evaluacion','bloqueado')),
  precio_input_1m  numeric(10,4) NOT NULL,
  precio_cached_1m numeric(10,4) NOT NULL,
  precio_output_1m numeric(10,4) NOT NULL,
  uso              text,
  notas            text,
  verificado_en    date NOT NULL
);
INSERT INTO ecai.modelos_catalogo (modelo, estado, precio_input_1m, precio_cached_1m, precio_output_1m, uso, notas, verificado_en) VALUES
 ('gpt-6-luna',    'permitido',  0.10, 0.01,  0.50, 'Clasificación, extracción, validaciones', 'El más barato del catálogo', '2026-12-21'),
 ('gpt-6.1-terra', 'permitido',  1.00, 0.05,  5.00, 'Redacción y revisión', NULL, '2026-12-21'),
 ('gpt-6.2-sol',   'permitido',  2.00, 0.10, 10.00, 'Análisis, investigación y planificación', NULL, '2026-12-21'),
 ('gpt-6.3-astra', 'bloqueado',  8.00, 0.40, 40.00, NULL, 'Bloqueado inicialmente por decisión de Gustavo', '2026-12-21'),
 ('gpt-5.4-mini',  'evaluacion', 0.75, 0.075, 4.50, 'Alternativa de clasificación a evaluar', '7,5 veces el precio de gpt-6-luna; solo si mejora la calidad', '2026-12-21'),
 ('gpt-5.4-nano',  'evaluacion', 0.20, 0.02,  1.25, 'Alternativa de extracción a evaluar', 'Marcado como deprecado por OpenAI; el doble que gpt-6-luna', '2026-12-21')
ON CONFLICT (modelo) DO UPDATE SET estado = EXCLUDED.estado, precio_input_1m = EXCLUDED.precio_input_1m,
  precio_cached_1m = EXCLUDED.precio_cached_1m, precio_output_1m = EXCLUDED.precio_output_1m, uso = EXCLUDED.uso,
  notas = EXCLUDED.notas, verificado_en = EXCLUDED.verificado_en;

-- El planificador deja astra y pasa a sol
UPDATE ecai.modelos SET modelo = 'gpt-6.2-sol', precio_input_1m = 2.00, precio_cached_1m = 0.10, precio_output_1m = 10.00,
       notas = 'Plan editorial mensual (gpt-6.3-astra bloqueado)', actualizado_en = now()
 WHERE rol = 'planificador' AND modelo <> 'gpt-6.2-sol';
-- Rol de evaluación: solo se usa con prompts de evaluación explícitos, nunca como respaldo automático
INSERT INTO ecai.modelos (rol, modelo, temperatura, max_tokens_salida, precio_input_1m, precio_cached_1m, precio_output_1m, activo, notas)
VALUES ('clasificador_eval', 'gpt-5.4-mini', NULL, 1000, 0.75, 0.075, 4.50, true, 'Comparación de calidad contra gpt-6-luna')
ON CONFLICT (rol) DO NOTHING;
DO $m$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'modelos_modelo_catalogo_fk') THEN
    ALTER TABLE ecai.modelos ADD CONSTRAINT modelos_modelo_catalogo_fk FOREIGN KEY (modelo) REFERENCES ecai.modelos_catalogo(modelo);
  END IF;
END $m$;

-- prompt_obtener rechaza modelos bloqueados (WF00 lo llama antes de cada llamada a OpenAI)
CREATE OR REPLACE FUNCTION ecai.prompt_obtener(p_clave text, p_version integer DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE p ecai.prompts%ROWTYPE; m ecai.modelos%ROWTYPE; est text;
BEGIN
  SELECT * INTO p FROM ecai.prompts WHERE clave = p_clave
     AND ((p_version IS NULL AND estado = 'activo') OR version = p_version);
  IF NOT FOUND THEN RAISE EXCEPTION 'Prompt no encontrado: % v%', p_clave, COALESCE(p_version::text, 'activa'); END IF;
  SELECT * INTO m FROM ecai.modelos WHERE rol = p.rol_modelo AND activo;
  IF NOT FOUND THEN RAISE EXCEPTION 'Rol de modelo sin configurar o inactivo: %', p.rol_modelo; END IF;
  SELECT estado INTO est FROM ecai.modelos_catalogo WHERE modelo = m.modelo;
  IF est IS DISTINCT FROM 'permitido' AND NOT (est = 'evaluacion' AND p.rol_modelo LIKE '%\_eval') THEN
    RAISE EXCEPTION 'Modelo % no permitido (estado %) para el rol %', m.modelo, COALESCE(est, 'sin catálogo'), p.rol_modelo;
  END IF;
  RETURN jsonb_build_object('clave', p.clave, 'version', p.version, 'hash', p.hash, 'sistema', p.sistema,
    'plantilla', p.plantilla, 'variables', p.variables, 'rol_modelo', p.rol_modelo,
    'modelo', m.modelo, 'temperatura', m.temperatura, 'max_tokens_salida', m.max_tokens_salida);
END $$;

-- El costo se calcula con el precio del modelo realmente usado
CREATE OR REPLACE FUNCTION ecai.registrar_consumo(
  p_ejecucion uuid, p_workflow text, p_componente text, p_rol text, p_modelo text,
  p_usage jsonb, p_prompt_clave text DEFAULT NULL, p_prompt_version integer DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  pi numeric; pc numeric; po numeric;
  t_in int := COALESCE((p_usage->>'prompt_tokens')::int, (p_usage->>'input_tokens')::int, 0);
  t_cached int := COALESCE((p_usage->'prompt_tokens_details'->>'cached_tokens')::int, (p_usage->'input_tokens_details'->>'cached_tokens')::int, 0);
  t_out int := COALESCE((p_usage->>'completion_tokens')::int, (p_usage->>'output_tokens')::int, 0);
  costo numeric;
BEGIN
  SELECT precio_input_1m, precio_cached_1m, precio_output_1m INTO pi, pc, po FROM ecai.modelos_catalogo WHERE modelo = p_modelo;
  IF NOT FOUND THEN
    SELECT precio_input_1m, precio_cached_1m, precio_output_1m INTO pi, pc, po FROM ecai.modelos WHERE rol = p_rol;
  END IF;
  IF pi IS NULL THEN RAISE EXCEPTION 'Modelo sin precio configurado: rol=%, modelo=%', p_rol, p_modelo; END IF;
  costo := ((t_in - t_cached) * pi + t_cached * pc + t_out * po) / 1000000.0;
  INSERT INTO ecai.consumo_ia (ejecucion_id, workflow, componente, rol_modelo, modelo, prompt_clave, prompt_version,
                               tokens_input, tokens_cached, tokens_output, costo_usd, modo_prueba)
  VALUES (p_ejecucion, p_workflow, p_componente, p_rol, p_modelo, p_prompt_clave, p_prompt_version,
          t_in, t_cached, t_out, costo, ecai.modo_prueba());
  RETURN jsonb_build_object('costo_usd', round(costo, 6), 'tokens_input', t_in, 'tokens_cached', t_cached,
                            'tokens_output', t_out, 'presupuesto', ecai.presupuesto_estado(p_ejecucion));
END $$;

-- Consumo por mes, workflow, componente (agente), rol y modelo
CREATE OR REPLACE VIEW ecai.v_consumo_detalle AS
SELECT to_char(creado_en AT TIME ZONE 'America/Argentina/Buenos_Aires', 'YYYY-MM') AS mes,
       workflow, componente AS agente, rol_modelo AS rol, modelo, modo_prueba,
       count(*) AS llamadas, sum(tokens_input) AS tokens_input, sum(tokens_cached) AS tokens_cached,
       sum(tokens_output) AS tokens_output, round(sum(costo_usd), 6) AS costo_usd
FROM ecai.consumo_ia GROUP BY 1, 2, 3, 4, 5, 6;

GRANT SELECT ON ecai.modelos_catalogo, ecai.v_consumo_detalle TO ecai_rw, ecai_ro;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('007', 'Catálogo de modelos permitidos, astra bloqueado, costo por modelo real, consumo detallado')
ON CONFLICT (version) DO NOTHING;
COMMIT;
