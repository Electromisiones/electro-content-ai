-- Electro Content AI · Migración 019 · Búsqueda: más peso a las palabras de la consulta que a los sinónimos (2026-12-29)
-- Con la 018 todas las consultas encontraban resultados, pero los sinónimos agregados (diferencial, termomagnético...)
-- dominaban el orden y 12 consultas distintas devolvían casi los mismos 15 fragmentos. Ahora el puntaje cuenta
-- sobre todo las palabras propias de cada consulta; los sinónimos solo amplían lo que se puede encontrar.
-- Corrige además el orden previo al límite (ordenaba por la columna de texto en lugar de la de relevancia).
BEGIN;

CREATE OR REPLACE FUNCTION ecai.fuentes_buscar(p_consulta text, p_limite integer DEFAULT 8, p_dominios text[] DEFAULT NULL) RETURNS jsonb
LANGUAGE sql STABLE AS $$
  WITH t AS (
    SELECT ARRAY(SELECT DISTINCT lexeme FROM unnest(to_tsvector('spanish', COALESCE(p_consulta, '')))) AS propias,
           ARRAY(SELECT DISTINCT lexeme FROM unnest(to_tsvector('spanish', ecai.consulta_expandir(COALESCE(p_consulta, ''))))) AS todas
  ), q AS (
    SELECT CASE WHEN cardinality(todas) = 0 THEN NULL
                ELSE to_tsquery('spanish', array_to_string(ARRAY(SELECT quote_literal(x) FROM unnest(todas) x), ' | ')) END AS q,
           CASE WHEN cardinality(propias) = 0 THEN NULL
                ELSE to_tsquery('spanish', array_to_string(ARRAY(SELECT quote_literal(x) FROM unnest(propias) x), ' | ')) END AS qp,
           propias, todas FROM t
  )
  SELECT COALESCE(jsonb_agg(r ORDER BY r.rank DESC), '[]'::jsonb) FROM (
    SELECT g.id AS fragmento_id, f.id AS fuente_id, f.url, f.titulo, f.editor, f.licencia, g.texto,
           round((COALESCE(ts_rank_cd(g.tsv, q.qp), 0) * 4
                  * (1 + (SELECT count(*) FROM unnest(q.propias) x WHERE g.tsv @@ to_tsquery('spanish', quote_literal(x))))
                  + ts_rank_cd(g.tsv, q.q))::numeric, 4) AS rank
    FROM ecai.fuente_fragmentos g JOIN ecai.fuentes f ON f.id = g.fuente_id
    JOIN ecai.fuente_dominios d ON d.dominio = f.dominio AND d.estado = 'aprobado', q
    WHERE q.q IS NOT NULL AND g.vigente AND f.estado = 'vigente' AND g.tsv @@ q.q AND (p_dominios IS NULL OR f.dominio = ANY (p_dominios))
    ORDER BY 8 DESC  -- columna rank
    LIMIT LEAST(GREATEST(COALESCE(p_limite, 8), 1), 20)) r;
$$;

GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('019', 'Etapa 3: búsqueda con más peso a las palabras de la consulta')
ON CONFLICT (version) DO NOTHING;
COMMIT;
