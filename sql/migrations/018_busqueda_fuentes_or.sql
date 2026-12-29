-- Electro Content AI · Migración 018 · Búsqueda de fuentes con relevancia (2026-12-29)
-- La primera corrida del prototipo mostró que la búsqueda exigía todas las palabras de la consulta (AND): 8 de 12
-- consultas no devolvieron nada y el investigador trabajó con 11 fragmentos de 234. Ahora la búsqueda acepta
-- cualquier palabra (OR), ordena por relevancia, premia los fragmentos que coinciden con más términos y suma
-- sinónimos del rubro (magnetotérmico, disyuntor, llave térmica, RCD, etc.). Firma y salida sin cambios.
BEGIN;

CREATE OR REPLACE FUNCTION ecai.consulta_expandir(p_consulta text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT p_consulta
    || CASE WHEN p_consulta ~* 'termomagn|magnetot|t[eé]rmica|breaker|pia\M' THEN ' termomagnético magnetotérmico automático térmica' ELSE '' END
    || CASE WHEN p_consulta ~* 'diferencial|disyuntor|rcd|rccb|id\M|fuga' THEN ' diferencial disyuntor residual fuga' ELSE '' END
    || CASE WHEN p_consulta ~* 'curva' THEN ' curva disparo característica' ELSE '' END
    || CASE WHEN p_consulta ~* 'sensibilidad|30 ?ma|300 ?ma' THEN ' sensibilidad mA' ELSE '' END;
$$;

CREATE OR REPLACE FUNCTION ecai.fuentes_buscar(p_consulta text, p_limite integer DEFAULT 8, p_dominios text[] DEFAULT NULL) RETURNS jsonb
LANGUAGE sql STABLE AS $$
  WITH t AS (
    SELECT array_agg(DISTINCT lexeme) AS lex FROM unnest(to_tsvector('spanish', ecai.consulta_expandir(COALESCE(p_consulta, ''))))
  ), q AS (
    SELECT CASE WHEN lex IS NULL THEN NULL ELSE to_tsquery('spanish', array_to_string(ARRAY(SELECT quote_literal(x) FROM unnest(lex) x), ' | ')) END AS q,
           lex FROM t
  )
  SELECT COALESCE(jsonb_agg(r ORDER BY r.rank DESC), '[]'::jsonb) FROM (
    SELECT g.id AS fragmento_id, f.id AS fuente_id, f.url, f.titulo, f.editor, f.licencia, g.texto,
           round((ts_rank_cd(g.tsv, q.q) * (1 + (SELECT count(*) FROM unnest(q.lex) x WHERE g.tsv @@ to_tsquery('spanish', quote_literal(x)))))::numeric, 4) AS rank
    FROM ecai.fuente_fragmentos g JOIN ecai.fuentes f ON f.id = g.fuente_id
    JOIN ecai.fuente_dominios d ON d.dominio = f.dominio AND d.estado = 'aprobado', q
    WHERE q.q IS NOT NULL AND g.vigente AND f.estado = 'vigente' AND g.tsv @@ q.q AND (p_dominios IS NULL OR f.dominio = ANY (p_dominios))
    ORDER BY 8 DESC  -- columna rank
    LIMIT LEAST(GREATEST(COALESCE(p_limite, 8), 1), 20)) r;
$$;

GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('018', 'Etapa 3: búsqueda de fuentes por relevancia (OR, sinónimos)')
ON CONFLICT (version) DO NOTHING;
COMMIT;
