-- Electro Content AI · Migración 011 · Une la marca duplicada "schneider" (sembrada desde public.productos) con "schneider_electric".
-- La 010 sembró las marcas del catálogo con su nombre tal cual; "SCHNEIDER" generó el código "schneider", alias de "schneider_electric".
BEGIN;

UPDATE ecai.marcas m SET campanas = ARRAY(SELECT DISTINCT unnest(m.campanas || d.campanas))
FROM ecai.marcas d WHERE m.codigo = 'schneider_electric' AND d.codigo = 'schneider';

UPDATE ecai.mc_clasificacion_v2 SET marcas = ARRAY(SELECT DISTINCT x FROM unnest(array_replace(marcas, 'schneider', 'schneider_electric')) x)
WHERE 'schneider' = ANY (marcas);
UPDATE ecai.mc_clasificacion_v2 SET marcas_propuestas = array_remove(marcas_propuestas, 'schneider') WHERE 'schneider' = ANY (marcas_propuestas);

DELETE FROM ecai.marcas WHERE codigo = 'schneider';

-- Orden determinista si dos marcas coinciden: primero aprobadas, luego coincidencia exacta de código.
CREATE OR REPLACE FUNCTION ecai.marca_normalizar(p text) RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT m.codigo FROM ecai.marcas m
  WHERE m.estado <> 'rechazada'
    AND (m.codigo = ecai.slug(p) OR ecai.slug(p) = ANY (SELECT ecai.slug(a) FROM unnest(m.alias) a))
  ORDER BY (m.estado = 'aprobada') DESC, (m.codigo = ecai.slug(p)) DESC, m.codigo LIMIT 1;
$$;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('011', 'Etapa 2: marca schneider unificada con schneider_electric')
ON CONFLICT (version) DO NOTHING;
COMMIT;
