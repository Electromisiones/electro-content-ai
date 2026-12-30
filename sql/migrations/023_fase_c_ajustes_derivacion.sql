-- Electro Content AI · Migración 023 · Ajustes de la Fase C tras la primera tanda de pruebas de efecto (2026-12-30)
-- 1. El revisor técnico marcaba como «requiere evidencia externa» cosas que no lo son: la falta de un revisor técnico
--    designado (el sistema ya bloquea la publicación) y afirmaciones que se resuelven acotándolas a lo que sí dicen las
--    fuentes. Eso derivaba contenidos a revisión humana sin necesidad.
-- 2. En modo prueba, una propuesta nueva de una clave que ya tiene versión vigente perdía contra la vigente del mismo
--    alcance, y no se podía probar (por ejemplo, las ponderaciones de revision.dimensiones v2).
-- Sin llaves dobles (ADR-004).
BEGIN;

CREATE OR REPLACE FUNCTION ecai.parametros_vigentes(p_fecha date DEFAULT CURRENT_DATE, p_campana text DEFAULT NULL,
  p_incluir_propuestos boolean DEFAULT false) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH c AS (
    SELECT DISTINCT ON (clave) clave, version, valor, estado, alcance, clase
    FROM ecai.parametros_estrategia
    WHERE (estado = 'vigente' OR (p_incluir_propuestos AND estado = 'propuesto'))
      AND (alcance = 'global'
           OR (alcance = 'temporal' AND p_fecha BETWEEN vigente_desde AND vigente_hasta)
           OR (alcance = 'campana' AND campana = p_campana))
    -- Sin modo prueba solo hay vigentes. En modo prueba, dentro del mismo alcance gana la versión más nueva (la propuesta
    -- que se quiere probar); la huella del contenido la marca como «propuesto» y contenido_decidir no deja aprobarlo.
    ORDER BY clave, CASE alcance WHEN 'campana' THEN 1 WHEN 'temporal' THEN 2 ELSE 3 END, version DESC
  )
  SELECT COALESCE(jsonb_object_agg(clave, jsonb_build_object('valor', valor, 'version', version, 'estado', estado,
           'alcance', alcance, 'clase', clase)), '{}') FROM c;
$$;

DO $pr$
DECLARE p record; nuevo text;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'revisor.contenido' AND version >= 3) THEN RETURN; END IF;
  SELECT * INTO p FROM ecai.prompts WHERE clave = 'revisor.contenido' AND estado = 'activo';
  nuevo := replace(p.sistema,
    'Para cada hallazgo decidís si se puede resolver con las fuentes disponibles (resoluble_con_fuentes) o si necesita información que no está en ellas (requiere_evidencia_externa): en ese caso, una persona técnica tiene que resolverlo y no se debe pedir al redactor que lo complete.',
    'Para cada hallazgo decidís su resolución. Es resoluble_con_fuentes si el redactor puede corregirlo con los fragmentos disponibles, incluso quitando la afirmación o acotándola a lo que sí respaldan. Es requiere_evidencia_externa SOLO si el contenido no puede cumplir su objetivo sin una información que las fuentes no tienen (por ejemplo, una indicación de seguridad imprescindible para el lector): en ese caso una persona técnica tiene que resolverlo y no se le pide al redactor que lo complete. No reportes como hallazgo la falta de un revisor técnico designado ni el bloqueo de publicación: eso ya lo controla el sistema.');
  IF nuevo = p.sistema THEN RAISE EXCEPTION 'No se encontró el texto a reemplazar en revisor.contenido'; END IF;
  PERFORM ecai.prompt_publicar('revisor.contenido', p.rol_modelo, nuevo, p.plantilla, p.variables,
    'v3 Fase C: requiere_evidencia_externa solo si la información falta y es imprescindible; no reportar el bloqueo de publicación');
END $pr$;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('023', 'Fase C: ajuste de derivación del revisor técnico y propuestas en modo prueba')
ON CONFLICT (version) DO NOTHING;
COMMIT;
