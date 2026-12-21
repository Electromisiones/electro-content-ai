-- Electro Content AI · Migración 009 · Evidencia textual de cada clasificación (pedido de Gustavo, 2026-12-21)
-- El modelo cita frases exactas del correo que respaldan cada campo; la base verifica que la cita exista en el texto.
-- Una cita que no aparece en el correo se marca como no verificada: la confianza declarada no reemplaza la verificación.
BEGIN;

ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS evidencia jsonb NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS evidencia_verificada jsonb NOT NULL DEFAULT '{}';

-- Normaliza texto para comparar citas: minúsculas, sin comillas tipográficas y con espacios simples.
CREATE OR REPLACE FUNCTION ecai.texto_normalizado(p text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$
  SELECT btrim(regexp_replace(translate(lower(COALESCE(p, '')), '“”‘’«»', '""''''""'), '\s+', ' ', 'g'));
$$;

-- Para cada campo devuelve true si la cita aparece literalmente en asunto, preheader, título o contenido; null si no hay cita.
CREATE OR REPLACE FUNCTION ecai.mc_verificar_evidencia(p_campana text, p_evidencia jsonb) RETURNS jsonb
LANGUAGE sql STABLE AS $$
  WITH fuente AS (
    SELECT ecai.texto_normalizado(concat_ws(' ', c.asunto, c.datos->'settings'->>'preview_text', c.titulo, x.texto)) AS t
    FROM ecai.mc_campanas c LEFT JOIN ecai.mc_contenidos x ON x.campana_id = c.id WHERE c.id = p_campana
  )
  SELECT COALESCE(jsonb_object_agg(e.key,
           CASE WHEN jsonb_typeof(e.value) <> 'string' OR btrim(e.value #>> '{}') = '' THEN NULL
                ELSE strpos(f.t, ecai.texto_normalizado(e.value #>> '{}')) > 0 END), '{}')
  FROM fuente f, jsonb_each(CASE WHEN jsonb_typeof(p_evidencia) = 'object' THEN p_evidencia ELSE '{}' END) e;
$$;

-- Guarda la clasificación (v2) y agrega evidencia y verificación en la misma transacción.
CREATE OR REPLACE FUNCTION ecai.mc_guardar_clasificacion_v3(p_ejecucion uuid, p_campana text, p_version integer, p_corrida integer,
  p_modelo text, p jsonb, p_meta jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE r jsonb; ev jsonb := CASE WHEN jsonb_typeof(p->'evidencia') = 'object' THEN p->'evidencia' ELSE '{}' END; ver jsonb;
BEGIN
  r := ecai.mc_guardar_clasificacion_v2(p_ejecucion, p_campana, p_version, p_corrida, p_modelo, p, p_meta);
  ver := ecai.mc_verificar_evidencia(p_campana, ev);
  UPDATE ecai.mc_clasificacion SET evidencia = ev, evidencia_verificada = ver
   WHERE campana_id = p_campana AND prompt_version = p_version AND corrida = p_corrida;
  RETURN r || jsonb_build_object('evidencia_verificada', ver);
END $$;

-- Prompt v3: igual a v2 más la regla de evidencia textual.
DO $p$
DECLARE s text; pl text;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v3 evidencia%') THEN RETURN; END IF;
  SELECT sistema, plantilla INTO s, pl FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v2 taxonomía%';
  IF s IS NULL THEN RAISE EXCEPTION 'Falta el prompt v2 de clasificacion.campana'; END IF;
  s := replace(s, '- No inventes datos.',
    '- evidencia: objeto con una cita textual por campo (categoria, ocasion, tipo_contenido, objetivo, formato, publico), copiada EXACTAMENTE del asunto, preheader, título o contenido, de 3 a 15 palabras, sin cambiar ni una letra. Si ningún texto respalda el campo, null.' || E'\n' || '- No inventes datos.');
  s := replace(s, 'ambiguedad, justificacion (una frase).', 'ambiguedad, evidencia, justificacion (una frase).');
  PERFORM ecai.prompt_publicar('clasificacion.campana', 'clasificador', s, pl, '["campana"]',
    'v3 evidencia textual 009: v2 más citas exactas por campo, verificadas en la base');
END $p$;

GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('009', 'Etapa 2: evidencia textual verificada por campo en la clasificación')
ON CONFLICT (version) DO NOTHING;
COMMIT;
