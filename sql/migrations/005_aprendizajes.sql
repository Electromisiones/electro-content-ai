-- Electro Content AI · Migración 005 · Etapa 2: clasificación de campañas y memoria de aprendizajes
-- Sin llaves dobles literales: las variables del prompt se arman con chr() (ADR-004).
BEGIN;

-- 1. Memoria: naturaleza del aprendizaje y nivel de confianza
ALTER TABLE ecai.memoria ADD COLUMN IF NOT EXISTS naturaleza text NOT NULL DEFAULT 'hipotesis';
ALTER TABLE ecai.memoria ADD COLUMN IF NOT EXISTS nivel_confianza text;
DO $m$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'memoria_naturaleza_chk') THEN
    ALTER TABLE ecai.memoria ADD CONSTRAINT memoria_naturaleza_chk CHECK (naturaleza IN ('hecho','hipotesis','conclusion'));
    ALTER TABLE ecai.memoria ADD CONSTRAINT memoria_nivel_chk CHECK (nivel_confianza IS NULL OR nivel_confianza IN ('alta','media','baja'));
  END IF;
END $m$;
CREATE UNIQUE INDEX IF NOT EXISTS memoria_clave_vigente ON ecai.memoria (tipo, clave) WHERE estado <> 'retirada';

-- 2. Clasificación de campañas (una fila por campaña y versión de prompt)
CREATE TABLE IF NOT EXISTS ecai.mc_clasificacion (
  campana_id       text NOT NULL REFERENCES ecai.mc_campanas(id),
  prompt_version   integer NOT NULL,
  ocasion          text,
  tematica         text,
  categorias       text[] NOT NULL DEFAULT '{}',
  publico          text,
  tipo_contenido   text,
  objetivo         text,
  formato          text,
  senales          jsonb NOT NULL DEFAULT '{}',
  confianza        numeric(3,2) CHECK (confianza BETWEEN 0 AND 1),
  justificacion    text,
  modelo           text,
  ejecucion_id     uuid REFERENCES ecai.ejecuciones(id),
  creado_en        timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (campana_id, prompt_version)
);

-- 2b. Contenido de las campañas leído de Mailchimp (solo lectura, una vez por campaña). Los enlaces se guardan como texto: nunca se visitan.
CREATE TABLE IF NOT EXISTS ecai.mc_contenidos (
  campana_id   text PRIMARY KEY REFERENCES ecai.mc_campanas(id),
  texto        text,
  caracteres   integer GENERATED ALWAYS AS (length(texto)) STORED,
  enlaces      integer,
  dominios     text[] NOT NULL DEFAULT '{}',
  capturado_en timestamptz NOT NULL DEFAULT now()
);

-- 3. Rendimiento por campaña enviada: última foto de métricas, tasas sobre entregados y era de la audiencia
CREATE OR REPLACE VIEW ecai.v_campanas_rendimiento AS
WITH ult AS (
  SELECT DISTINCT ON (campana_id) * FROM ecai.mc_metricas ORDER BY campana_id, dia DESC
), cla AS (
  SELECT DISTINCT ON (campana_id) * FROM ecai.mc_clasificacion ORDER BY campana_id, prompt_version DESC
)
SELECT c.id, c.tipo, c.asunto, c.preheader, c.titulo,
       c.datos->'recipients'->>'segment_text' AS segmento_texto,
       (COALESCE(c.datos->'recipients'->>'segment_text', '') <> '' OR (c.segmento IS NOT NULL AND c.segmento <> '{}'::jsonb)) AS segmentada,
       c.enviada_en,
       (c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires') AS enviada_local,
       extract(isodow FROM c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires')::int AS dia_semana,
       extract(hour FROM c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires')::int AS hora,
       CASE WHEN c.enviada_en < '2026-07-08' THEN 'pre_repermiso' ELSE 'post_repermiso' END AS era,
       m.enviados, m.entregados, m.clics_unicos, m.bajas, m.quejas, m.rebotes_duros,
       round(m.clics_unicos::numeric / NULLIF(m.entregados, 0), 5) AS tasa_clic_unica,
       round(m.bajas::numeric / NULLIF(m.entregados, 0), 5) AS tasa_baja,
       round((m.datos->'opens'->>'proxy_excluded_unique_opens')::numeric / NULLIF(m.entregados, 0), 5) AS tasa_apertura_sin_proxy,
       round(m.rebotes_duros::numeric / NULLIF(m.enviados, 0), 5) AS tasa_rebote_duro,
       m.dia AS metricas_al,
       k.prompt_version, k.ocasion, k.tematica, k.categorias, k.publico, k.tipo_contenido, k.objetivo, k.formato, k.senales, k.confianza
FROM ecai.mc_campanas c
JOIN ult m ON m.campana_id = c.id
LEFT JOIN cla k ON k.campana_id = c.id
WHERE c.estado = 'sent' AND c.tipo IN ('regular', 'variate') AND m.entregados > 0;

-- 4. Funciones para WF02
CREATE OR REPLACE FUNCTION ecai.mc_campanas_sin_clasificar(p_version integer, p_limite integer DEFAULT 10) RETURNS jsonb
LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(x ORDER BY x->>'enviada_local' DESC), '[]'::jsonb) FROM (
    SELECT jsonb_build_object('id', r.id, 'tipo', r.tipo, 'asunto', r.asunto, 'preheader', r.preheader, 'titulo', r.titulo,
             'segmento', r.segmento_texto, 'enviada_local', to_char(r.enviada_local, 'YYYY-MM-DD HH24:MI'),
             'remitente', c.datos->'settings'->>'from_name') AS x
    FROM ecai.v_campanas_rendimiento r JOIN ecai.mc_campanas c ON c.id = r.id
    WHERE NOT EXISTS (SELECT 1 FROM ecai.mc_clasificacion k WHERE k.campana_id = r.id AND k.prompt_version = p_version)
    ORDER BY r.enviada_en DESC LIMIT p_limite) s;
$$;

CREATE OR REPLACE FUNCTION ecai.mc_guardar_clasificacion(p_ejecucion uuid, p_campana text, p_version integer, p_modelo text, p jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO ecai.mc_clasificacion (campana_id, prompt_version, ocasion, tematica, categorias, publico, tipo_contenido, objetivo,
                                     formato, senales, confianza, justificacion, modelo, ejecucion_id)
  VALUES (p_campana, p_version, p->>'ocasion', p->>'tematica',
          COALESCE(ARRAY(SELECT jsonb_array_elements_text(COALESCE(p->'categorias_producto', '[]'))), '{}'),
          p->>'publico', p->>'tipo_contenido', p->>'objetivo_comercial', p->>'formato', COALESCE(p->'senales_asunto', '{}'),
          LEAST(GREATEST((p->>'confianza')::numeric, 0), 1), p->>'justificacion', p_modelo, p_ejecucion)
  ON CONFLICT (campana_id, prompt_version) DO UPDATE SET ocasion = EXCLUDED.ocasion, tematica = EXCLUDED.tematica,
    categorias = EXCLUDED.categorias, publico = EXCLUDED.publico, tipo_contenido = EXCLUDED.tipo_contenido,
    objetivo = EXCLUDED.objetivo, formato = EXCLUDED.formato, senales = EXCLUDED.senales, confianza = EXCLUDED.confianza,
    justificacion = EXCLUDED.justificacion, modelo = EXCLUDED.modelo, ejecucion_id = EXCLUDED.ejecucion_id, creado_en = now();
  RETURN jsonb_build_object('campana', p_campana, 'version', p_version);
END $$;

-- Guarda un aprendizaje como propuesta; si ya hay uno vigente con la misma clave, lo retira y deja el nuevo.
CREATE OR REPLACE FUNCTION ecai.memoria_proponer(p_ejecucion uuid, p jsonb) RETURNS bigint
LANGUAGE plpgsql AS $$
DECLARE nid bigint;
BEGIN
  UPDATE ecai.memoria SET estado = 'retirada', valido_hasta = current_date
   WHERE tipo = p->>'tipo' AND clave = p->>'clave' AND estado = 'propuesta';
  INSERT INTO ecai.memoria (tipo, alcance, clave, contenido, datos, evidencia, confianza, es_hipotesis, naturaleza, nivel_confianza,
                            estado, origen, ejecucion_id, valido_desde)
  VALUES (p->>'tipo', COALESCE(p->>'alcance', 'permanente'), p->>'clave', p->>'contenido', COALESCE(p->'datos', '{}'),
          COALESCE(p->'evidencia', '[]'), (p->>'confianza')::numeric, (p->>'naturaleza') <> 'hecho', p->>'naturaleza',
          p->>'nivel_confianza', 'propuesta', 'agente', p_ejecucion, current_date)
  ON CONFLICT DO NOTHING
  RETURNING id INTO nid;
  RETURN nid;
END $$;

GRANT SELECT ON ecai.mc_clasificacion, ecai.mc_contenidos, ecai.v_campanas_rendimiento TO ecai_ro, ecai_rw;
GRANT SELECT, INSERT, UPDATE ON ecai.mc_clasificacion, ecai.mc_contenidos TO ecai_rw;
GRANT EXECUTE ON FUNCTION ecai.mc_campanas_sin_clasificar(integer, integer), ecai.mc_guardar_clasificacion(uuid, text, integer, text, jsonb),
  ecai.memoria_proponer(uuid, jsonb) TO ecai_rw;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA ecai TO ecai_rw;

-- 5. Prompt de clasificación v1 (solo si no existe)
SELECT ecai.prompt_publicar('clasificacion.campana', 'clasificador',
'Sos analista de email marketing de Electro Misiones, una tienda de electricidad, iluminación, herramientas, tecnología y hogar de Misiones, Argentina. Clasificás campañas de email a partir de su asunto, preheader, título interno, segmento y fecha. No inventes: si un dato no se puede inferir, usá "desconocido" y bajá la confianza. Respondé solo con un objeto JSON con estas claves:
- ocasion: navidad, black_friday, cyber_monday, hot_sale, dia_del_padre, dia_de_la_madre, dia_del_nino, vuelta_al_cole, aniversario, temporada_calor, temporada_frio, otra_fecha, ninguna
- tematica: 2 a 5 palabras en español que describan el tema
- categorias_producto: lista con valores de electricidad_iluminacion, climatizacion, electrodomesticos_hogar, herramientas, tecnologia, audio, seguridad_camaras, movilidad, pinturas, general, desconocido
- publico: general, consumidor_final, profesional_electricista, empresas, clientes_recurrentes, clientes_inactivos, nuevos_suscriptos, segmento_afinidad, desconocido
- tipo_contenido: promocion_descuento, financiacion_cuotas, lanzamiento_novedad, contenido_educativo, evento_capacitacion, sorteo_concurso, reactivacion_permiso, institucional, recordatorio, desconocido
- objetivo_comercial: venta_directa, liquidacion, captacion_trafico, fidelizacion, reactivacion, generacion_leads, permiso_suscripcion, institucional
- formato: catalogo_multiproducto, producto_destacado, oferta_unica, contenido_editorial, anuncio_simple, desconocido
- senales_asunto: objeto con emoji (true/false), descuento_pct (número o null), monto_descuento (true/false), cuotas (true/false), urgencia (true/false), pregunta (true/false), curiosidad (true/false), longitud (cantidad de caracteres)
- confianza: número de 0 a 1
- justificacion: una frase corta',
'Campaña:
' || repeat(chr(123), 2) || 'campana' || repeat(chr(125), 2),
'["campana"]', 'Etapa 2: clasificación de campañas históricas')
WHERE NOT EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'clasificacion.campana');

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('005', 'Etapa 2: clasificación de campañas, vista de rendimiento y memoria con naturaleza')
ON CONFLICT (version) DO NOTHING;
COMMIT;
