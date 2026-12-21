-- Electro Content AI · Migración 008 · Etapa 2: taxonomía estable y clasificación v2 (segunda prueba de 30 campañas)
-- Sin llaves dobles literales: las variables del prompt se arman con chr() (ADR-004).
-- Solo usa datos guardados en Neon y lo leído de Mailchimp en modo lectura. Nada de PrestaShop.
BEGIN;

-- 1. Taxonomía versionada: códigos estables por dimensión. Un código no se renombra: si cambia, se retira y se crea otro.
CREATE TABLE IF NOT EXISTS ecai.taxonomia (
  dimension   text NOT NULL CHECK (dimension IN ('categoria','ocasion','tipo_contenido','objetivo','formato','publico')),
  codigo      text NOT NULL,
  etiqueta    text NOT NULL,
  descripcion text,
  version     integer NOT NULL DEFAULT 1,
  activo      boolean NOT NULL DEFAULT true,
  PRIMARY KEY (dimension, codigo)
);

INSERT INTO ecai.taxonomia (dimension, codigo, etiqueta, descripcion) VALUES
 ('categoria','iluminacion','Iluminación','lámparas, LED, luminarias, reflectores, tiras'),
 ('categoria','material_electrico','Material eléctrico','cables, térmicas, disyuntores, tomas, cajas, caños'),
 ('categoria','climatizacion','Climatización','aires acondicionados, ventiladores, calefactores, estufas'),
 ('categoria','electrodomesticos','Electrodomésticos','heladeras, lavarropas, cocina, pequeños electrodomésticos, termotanques eléctricos o a gas'),
 ('categoria','herramientas','Herramientas','herramientas eléctricas y manuales, accesorios'),
 ('categoria','tecnologia','Tecnología','informática, celulares, accesorios, hogar inteligente que no sea seguridad'),
 ('categoria','audio_video','Audio y video','auriculares, parlantes, televisores, proyectores'),
 ('categoria','seguridad','Seguridad','cámaras, alarmas, cerraduras inteligentes, porteros'),
 ('categoria','movilidad','Movilidad','bicicletas, monopatines, motos eléctricas'),
 ('categoria','hogar_jardin','Hogar y jardín','bazar, jardín, piletas, bombas de agua, muebles'),
 ('categoria','energia_solar','Energía solar','paneles, inversores, baterías, termotanques solares'),
 ('categoria','multicategoria','Varias categorías','oferta general sin una categoría dominante'),
 ('categoria','sin_producto','Sin producto','mensaje institucional o de permiso sin productos'),
 ('categoria','desconocido','Desconocido','no se puede inferir'),
 ('ocasion','navidad','Navidad',NULL), ('ocasion','fin_de_anio','Fin de año y Reyes',NULL),
 ('ocasion','black_friday','Black Friday',NULL), ('ocasion','cyber_monday','Cyber Monday',NULL), ('ocasion','hot_sale','Hot Sale',NULL),
 ('ocasion','dia_del_padre','Día del Padre',NULL), ('ocasion','dia_de_la_madre','Día de la Madre',NULL), ('ocasion','dia_del_nino','Día del Niño',NULL),
 ('ocasion','vuelta_al_cole','Vuelta al cole',NULL), ('ocasion','aniversario','Aniversario de la tienda',NULL),
 ('ocasion','temporada_calor','Temporada de calor',NULL), ('ocasion','temporada_frio','Temporada de frío',NULL),
 ('ocasion','otra_fecha','Otra fecha comercial',NULL), ('ocasion','ninguna','Sin ocasión',NULL),
 ('tipo_contenido','promocion_descuento','Promoción con descuento',NULL), ('tipo_contenido','financiacion_cuotas','Financiación y cuotas',NULL),
 ('tipo_contenido','lanzamiento_novedad','Lanzamiento o novedad',NULL), ('tipo_contenido','contenido_educativo','Contenido educativo',NULL),
 ('tipo_contenido','evento_capacitacion','Evento o capacitación',NULL), ('tipo_contenido','sorteo_concurso','Sorteo o concurso',NULL),
 ('tipo_contenido','reactivacion_permiso','Reactivación o permiso',NULL), ('tipo_contenido','institucional','Institucional',NULL),
 ('tipo_contenido','recordatorio','Recordatorio',NULL), ('tipo_contenido','desconocido','Desconocido',NULL),
 ('objetivo','venta_directa','Venta directa',NULL), ('objetivo','liquidacion','Liquidación de stock',NULL),
 ('objetivo','captacion_trafico','Tráfico al sitio',NULL), ('objetivo','fidelizacion','Fidelización',NULL),
 ('objetivo','reactivacion','Reactivación',NULL), ('objetivo','generacion_leads','Generación de consultas',NULL),
 ('objetivo','permiso_suscripcion','Permiso de suscripción',NULL), ('objetivo','institucional','Institucional',NULL),
 ('formato','catalogo_multiproducto','Catálogo de varios productos',NULL), ('formato','producto_destacado','Producto destacado',NULL),
 ('formato','oferta_unica','Oferta única',NULL), ('formato','contenido_editorial','Contenido editorial',NULL),
 ('formato','anuncio_simple','Anuncio simple',NULL), ('formato','desconocido','Desconocido',NULL),
 ('publico','toda_la_audiencia','Toda la audiencia','sin segmentación'),
 ('publico','consumidor_final','Consumidor final',NULL), ('publico','profesional_electricista','Profesional o electricista',NULL),
 ('publico','empresas','Empresas',NULL), ('publico','clientes_recurrentes','Clientes que ya compraron',NULL),
 ('publico','clientes_inactivos','Inactivos o poco interesados',NULL), ('publico','nuevos_suscriptos','Nuevos suscriptos',NULL),
 ('publico','carrito_abandonado','Abandonaron el carrito',NULL), ('publico','interesados_categoria','Interesados en una categoría',NULL),
 ('publico','prueba_interna','Envío de prueba interno',NULL), ('publico','desconocido','Desconocido',NULL)
ON CONFLICT (dimension, codigo) DO NOTHING;

CREATE OR REPLACE FUNCTION ecai.taxonomia_valida(p_dimension text, p_codigo text) RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM ecai.taxonomia WHERE dimension = p_dimension AND codigo = p_codigo AND activo);
$$;

-- 2. Público declarado: el público que eligió quien envió la campaña, resuelto con la estructura de Mailchimp guardada en Neon.
CREATE TABLE IF NOT EXISTS ecai.mc_segmentos_campana (
  campana_id        text PRIMARY KEY REFERENCES ecai.mc_campanas(id),
  recipients        jsonb NOT NULL,
  tipo              text NOT NULL CHECK (tipo IN ('toda_la_audiencia','segmento_guardado','condiciones')),
  descripcion       text NOT NULL,
  publico_declarado text NOT NULL,
  resuelto          boolean NOT NULL,
  capturado_en      timestamptz NOT NULL DEFAULT now()
);

-- Asigna un código de público a partir de un nombre de segmento, etiqueta o grupo (reglas fijas, sin IA).
CREATE OR REPLACE FUNCTION ecai.mc_publico_por_nombre(p_texto text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    WHEN p_texto IS NULL OR p_texto = '' THEN 'toda_la_audiencia'
    WHEN p_texto ~* '(test|prueba|interno)' THEN 'prueba_interna'
    WHEN p_texto ~* 'carrito' THEN 'carrito_abandonado'
    WHEN p_texto ~* 'empresa' THEN 'empresas'
    WHEN p_texto ~* '(electricist|profesional|instalador)' THEN 'profesional_electricista'
    WHEN p_texto ~* '(nuevo|recien|reciente|bienvenid)' THEN 'nuevos_suscriptos'
    WHEN p_texto ~* '(inactiv|menos interesad|no abr|dormid|reactiv)' THEN 'clientes_inactivos'
    WHEN p_texto ~* '(compr|cliente)' THEN 'clientes_recurrentes'
    WHEN p_texto ~* '(interes|afinidad|categor)' THEN 'interesados_categoria'
    ELSE 'desconocido' END;
$$;

-- Guarda los destinatarios de una campaña (GET /campaigns/{id}?fields=recipients) y resuelve ids contra ecai.mc_estructura.
CREATE OR REPLACE FUNCTION ecai.mc_guardar_destinatarios(p_campana text, p_recipients jsonb) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
  so jsonb := COALESCE(p_recipients->'segment_opts', '{}');
  seg_id text := so->>'saved_segment_id';
  nombre text; partes text[] := '{}'; cond jsonb; v text; n text;
  t text; desc_ text; pub text; ok boolean := true;
BEGIN
  IF seg_id IS NOT NULL AND seg_id <> '0' THEN
    SELECT e.nombre INTO nombre FROM ecai.mc_estructura e WHERE e.tipo = 'segmento' AND e.id = seg_id;
    t := 'segmento_guardado';
    desc_ := 'Segmento: ' || COALESCE(nombre, 'id ' || seg_id || ' (ya no existe)');
    ok := nombre IS NOT NULL;
  ELSIF jsonb_typeof(so->'conditions') = 'array' AND jsonb_array_length(so->'conditions') > 0 THEN
    t := 'condiciones';
    FOR cond IN SELECT * FROM jsonb_array_elements(so->'conditions') LOOP
      IF cond->>'condition_type' IN ('StaticSegment') OR cond->>'field' = 'static_segment' THEN
        SELECT e.nombre INTO n FROM ecai.mc_estructura e WHERE e.tipo IN ('etiqueta','segmento') AND e.id = cond->>'value';
        partes := partes || ('Etiqueta ' || COALESCE(n, 'id ' || (cond->>'value')) || CASE WHEN cond->>'op' LIKE 'static_not%' THEN ' (excluida)' ELSE '' END);
        ok := ok AND n IS NOT NULL;
      ELSIF cond->>'condition_type' = 'Interests' OR cond->>'field' LIKE 'interests-%' THEN
        FOR v IN SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(cond->'value') = 'array' THEN cond->'value' ELSE jsonb_build_array(cond->'value') END) LOOP
          SELECT e.nombre INTO n FROM ecai.mc_estructura e WHERE e.tipo IN ('grupo','interes') AND e.id = v;
          partes := partes || ('Grupo ' || COALESCE(n, 'id ' || v) || CASE WHEN cond->>'op' LIKE 'interestnone%' THEN ' (excluido)' ELSE '' END);
          ok := ok AND n IS NOT NULL;
        END LOOP;
      ELSE
        partes := partes || (COALESCE(cond->>'condition_type', 'Condición') || ': ' || COALESCE(cond->>'field', '') || ' ' || COALESCE(cond->>'op', '') || ' ' || COALESCE(cond->>'value', ''));
      END IF;
    END LOOP;
    desc_ := (CASE WHEN so->>'match' = 'any' THEN 'Cualquiera de: ' ELSE 'Todas: ' END) || array_to_string(partes, '; ');
    nombre := array_to_string(partes, ' ');
  ELSE
    t := 'toda_la_audiencia'; desc_ := 'Toda la audiencia'; nombre := '';
  END IF;
  pub := ecai.mc_publico_por_nombre(nombre);
  INSERT INTO ecai.mc_segmentos_campana (campana_id, recipients, tipo, descripcion, publico_declarado, resuelto)
  VALUES (p_campana, p_recipients, t, desc_, pub, ok)
  ON CONFLICT (campana_id) DO UPDATE SET recipients = EXCLUDED.recipients, tipo = EXCLUDED.tipo, descripcion = EXCLUDED.descripcion,
    publico_declarado = EXCLUDED.publico_declarado, resuelto = EXCLUDED.resuelto, capturado_en = now();
  RETURN jsonb_build_object('campana', p_campana, 'tipo', t, 'descripcion', desc_, 'publico_declarado', pub, 'resuelto', ok);
END $$;

-- 3. Contenido: se guarda el texto plano sin direcciones web (los enlaces se cuentan, nunca se visitan).
CREATE OR REPLACE FUNCTION ecai.mc_guardar_contenido(p_campana text, p_texto text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE urls text[]; limpio text;
BEGIN
  SELECT COALESCE(array_agg(m[1]), '{}') INTO urls FROM regexp_matches(COALESCE(p_texto, ''), '(https?://[^\s\)\]>"]+)', 'g') AS m;
  limpio := regexp_replace(COALESCE(p_texto, ''), 'https?://[^\s\)\]>"]+', '[enlace]', 'g');
  limpio := regexp_replace(limpio, '\*\|[A-Z_:]+\|\*', '', 'g');            -- etiquetas de combinación de Mailchimp
  limpio := regexp_replace(limpio, '[ \t]+', ' ', 'g');
  limpio := regexp_replace(limpio, '(\s*\n){3,}', E'\n\n', 'g');
  INSERT INTO ecai.mc_contenidos (campana_id, texto, enlaces, dominios)
  VALUES (p_campana, btrim(limpio), COALESCE(array_length(urls, 1), 0),
          COALESCE((SELECT array_agg(DISTINCT lower(substring(u FROM '^https?://([^/:?#]+)'))) FROM unnest(urls) u), '{}'))
  ON CONFLICT (campana_id) DO UPDATE SET texto = EXCLUDED.texto, enlaces = EXCLUDED.enlaces, dominios = EXCLUDED.dominios, capturado_en = now();
  RETURN jsonb_build_object('campana', p_campana, 'caracteres', length(btrim(limpio)), 'enlaces', COALESCE(array_length(urls, 1), 0));
END $$;

-- 4. Señales del asunto calculadas por reglas (no por IA): largo, emoji, descuento, cuotas, urgencia, pregunta.
CREATE OR REPLACE FUNCTION ecai.mc_senales_asunto(p_asunto text) RETURNS jsonb
LANGUAGE sql IMMUTABLE AS $$
  SELECT jsonb_build_object(
    'longitud', char_length(COALESCE(p_asunto, '')),
    'emoji', COALESCE(p_asunto, '') ~ '[\u2600-\u27BF\U0001F000-\U0001FAFF]',
    'descuento_pct', (substring(COALESCE(p_asunto, '') FROM '(\d{1,2})\s?%'))::int,
    'cuotas', COALESCE(p_asunto, '') ~* 'cuota',
    'urgencia', COALESCE(p_asunto, '') ~* '(últim|ultim|hoy|solo por|sólo por|termina|hasta el|\d+\s?h(s|oras)?\b|quedan)',
    'pregunta', COALESCE(p_asunto, '') ~ '[¿?]',
    'mayusculas', COALESCE(p_asunto, '') ~ '\m[A-ZÁÉÍÓÚÑ]{4,}\M');
$$;

-- 5. Clasificación v2: corrida (1 o 2, para medir consistencia), categoría principal y secundarias, público declarado e inferido,
--    confianza por campo y costo de cada llamada.
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS corrida smallint NOT NULL DEFAULT 1;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS categoria_principal text;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS categorias_secundarias text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS publico_declarado text;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS publico_inferido text;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS confianza_campos jsonb NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS productos text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS ambiguedad text;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS usa_contenido boolean NOT NULL DEFAULT false;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS validacion jsonb NOT NULL DEFAULT '[]';
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS prompt_hash text;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS taxonomia_version integer;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS tokens_input integer;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS tokens_output integer;
ALTER TABLE ecai.mc_clasificacion ADD COLUMN IF NOT EXISTS costo_usd numeric(12,6);
DO $pk$
BEGIN
  IF (SELECT array_length(conkey, 1) FROM pg_constraint WHERE conrelid = 'ecai.mc_clasificacion'::regclass AND contype = 'p') = 2 THEN
    ALTER TABLE ecai.mc_clasificacion DROP CONSTRAINT mc_clasificacion_pkey;
    ALTER TABLE ecai.mc_clasificacion ADD PRIMARY KEY (campana_id, prompt_version, corrida);
  END IF;
END $pk$;

-- La función v1 sigue funcionando (corrida 1) con la clave nueva.
CREATE OR REPLACE FUNCTION ecai.mc_guardar_clasificacion(p_ejecucion uuid, p_campana text, p_version integer, p_modelo text, p jsonb)
RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO ecai.mc_clasificacion (campana_id, prompt_version, corrida, ocasion, tematica, categorias, publico, tipo_contenido, objetivo,
                                     formato, senales, confianza, justificacion, modelo, ejecucion_id)
  VALUES (p_campana, p_version, 1, p->>'ocasion', p->>'tematica',
          COALESCE(ARRAY(SELECT jsonb_array_elements_text(COALESCE(p->'categorias_producto', '[]'))), '{}'),
          p->>'publico', p->>'tipo_contenido', p->>'objetivo_comercial', p->>'formato', COALESCE(p->'senales_asunto', '{}'),
          LEAST(GREATEST((p->>'confianza')::numeric, 0), 1), p->>'justificacion', p_modelo, p_ejecucion)
  ON CONFLICT (campana_id, prompt_version, corrida) DO UPDATE SET ocasion = EXCLUDED.ocasion, tematica = EXCLUDED.tematica,
    categorias = EXCLUDED.categorias, publico = EXCLUDED.publico, tipo_contenido = EXCLUDED.tipo_contenido,
    objetivo = EXCLUDED.objetivo, formato = EXCLUDED.formato, senales = EXCLUDED.senales, confianza = EXCLUDED.confianza,
    justificacion = EXCLUDED.justificacion, modelo = EXCLUDED.modelo, ejecucion_id = EXCLUDED.ejecucion_id, creado_en = now();
  RETURN jsonb_build_object('campana', p_campana, 'version', p_version);
END $$;

-- Valida cada código contra la taxonomía: un código fuera de la lista se guarda como 'desconocido' y queda anotado en validacion.
CREATE OR REPLACE FUNCTION ecai.mc_guardar_clasificacion_v2(p_ejecucion uuid, p_campana text, p_version integer, p_corrida integer,
  p_modelo text, p jsonb, p_meta jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
  val jsonb := '[]'; cat text; secs text[]; s text; secs_ok text[] := '{}';
  f text; dims constant text[] := ARRAY['ocasion','tipo_contenido','objetivo','formato','publico'];
  claves constant text[] := ARRAY['ocasion','tipo_contenido','objetivo_comercial','formato','publico_inferido'];
  vals text[] := '{}'; v text; conf jsonb := COALESCE(p->'confianza', '{}'); conf_global numeric;
BEGIN
  cat := p->>'categoria_principal';
  IF NOT ecai.taxonomia_valida('categoria', cat) THEN val := val || jsonb_build_object('campo', 'categoria_principal', 'valor', cat); cat := 'desconocido'; END IF;
  secs := COALESCE(ARRAY(SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(p->'categorias_secundarias') = 'array' THEN p->'categorias_secundarias' ELSE '[]' END)), '{}');
  FOREACH s IN ARRAY secs LOOP
    IF ecai.taxonomia_valida('categoria', s) THEN IF s <> cat AND NOT s = ANY (secs_ok) THEN secs_ok := secs_ok || s; END IF;
    ELSE val := val || jsonb_build_object('campo', 'categorias_secundarias', 'valor', s); END IF;
  END LOOP;
  FOR i IN 1..array_length(dims, 1) LOOP
    v := p->>claves[i];
    IF NOT ecai.taxonomia_valida(dims[i], v) THEN
      val := val || jsonb_build_object('campo', claves[i], 'valor', v);
      v := CASE WHEN dims[i] = 'ocasion' THEN 'ninguna' WHEN dims[i] = 'objetivo' THEN NULL ELSE 'desconocido' END;
    END IF;
    vals := vals || v;
  END LOOP;
  conf_global := CASE WHEN jsonb_typeof(conf) = 'object' THEN (conf->>'global')::numeric
                      WHEN jsonb_typeof(conf) = 'number' THEN conf::text::numeric END;
  INSERT INTO ecai.mc_clasificacion (campana_id, prompt_version, corrida, ocasion, tematica, categorias, categoria_principal, categorias_secundarias,
      publico, publico_declarado, publico_inferido, tipo_contenido, objetivo, formato, senales, confianza, confianza_campos, productos, ambiguedad,
      justificacion, modelo, ejecucion_id, usa_contenido, validacion, prompt_hash, taxonomia_version, tokens_input, tokens_output, costo_usd)
  SELECT p_campana, p_version, p_corrida, vals[1], p->>'tematica', ARRAY[cat] || secs_ok, cat, secs_ok,
      vals[5], sc.publico_declarado, vals[5], vals[2], vals[3], vals[4], ecai.mc_senales_asunto(c.asunto),
      LEAST(GREATEST(conf_global, 0), 1), CASE WHEN jsonb_typeof(conf) = 'object' THEN conf ELSE '{}' END,
      COALESCE(ARRAY(SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(p->'productos') = 'array' THEN p->'productos' ELSE '[]' END)), '{}'),
      NULLIF(p->>'ambiguedad', ''), p->>'justificacion', p_modelo, p_ejecucion,
      COALESCE((p_meta->>'usa_contenido')::boolean, false), val, p_meta->>'prompt_hash',
      (SELECT max(version) FROM ecai.taxonomia), (p_meta->>'tokens_input')::int, (p_meta->>'tokens_output')::int, (p_meta->>'costo_usd')::numeric
  FROM ecai.mc_campanas c LEFT JOIN ecai.mc_segmentos_campana sc ON sc.campana_id = c.id
  WHERE c.id = p_campana
  ON CONFLICT (campana_id, prompt_version, corrida) DO UPDATE SET ocasion = EXCLUDED.ocasion, tematica = EXCLUDED.tematica,
    categorias = EXCLUDED.categorias, categoria_principal = EXCLUDED.categoria_principal, categorias_secundarias = EXCLUDED.categorias_secundarias,
    publico = EXCLUDED.publico, publico_declarado = EXCLUDED.publico_declarado, publico_inferido = EXCLUDED.publico_inferido,
    tipo_contenido = EXCLUDED.tipo_contenido, objetivo = EXCLUDED.objetivo, formato = EXCLUDED.formato, senales = EXCLUDED.senales,
    confianza = EXCLUDED.confianza, confianza_campos = EXCLUDED.confianza_campos, productos = EXCLUDED.productos, ambiguedad = EXCLUDED.ambiguedad,
    justificacion = EXCLUDED.justificacion, modelo = EXCLUDED.modelo, ejecucion_id = EXCLUDED.ejecucion_id, usa_contenido = EXCLUDED.usa_contenido,
    validacion = EXCLUDED.validacion, prompt_hash = EXCLUDED.prompt_hash, taxonomia_version = EXCLUDED.taxonomia_version,
    tokens_input = EXCLUDED.tokens_input, tokens_output = EXCLUDED.tokens_output, costo_usd = EXCLUDED.costo_usd, creado_en = now();
  IF NOT FOUND THEN RAISE EXCEPTION 'Campaña inexistente: %', p_campana; END IF;
  RETURN jsonb_build_object('campana', p_campana, 'version', p_version, 'corrida', p_corrida, 'validacion', val);
END $$;

-- 6. Muestras: selección estratificada reproducible (años, temporada, segmentación, rendimiento y una pista de categoría por palabras).
CREATE TABLE IF NOT EXISTS ecai.mc_muestras (
  muestra     text NOT NULL,
  campana_id  text NOT NULL REFERENCES ecai.mc_campanas(id),
  estrato     jsonb NOT NULL,
  repetir     boolean NOT NULL DEFAULT false,
  creado_en   timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (muestra, campana_id)
);

CREATE OR REPLACE FUNCTION ecai.mc_muestra_crear(p_muestra text, p_cupos jsonb, p_repetir integer DEFAULT 10) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE n int;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.mc_muestras WHERE muestra = p_muestra) THEN
    RETURN (SELECT jsonb_build_object('muestra', p_muestra, 'campanas', count(*), 'repetir', count(*) FILTER (WHERE repetir), 'existente', true)
            FROM ecai.mc_muestras WHERE muestra = p_muestra);
  END IF;
  WITH base AS (
    SELECT r.id, r.asunto, r.titulo, r.preheader, r.segmentada, r.tasa_clic_unica,
      CASE WHEN extract(year FROM r.enviada_local) <= 2024 THEN 'a2023_2024'
           WHEN extract(year FROM r.enviada_local) = 2025 THEN 'a2025'
           WHEN r.era = 'pre_repermiso' THEN 'a2026_pre' ELSE 'a2026_post' END AS grupo,
      CASE WHEN extract(month FROM r.enviada_local) IN (12,1,2) THEN 'verano' WHEN extract(month FROM r.enviada_local) IN (3,4,5) THEN 'otono'
           WHEN extract(month FROM r.enviada_local) IN (6,7,8) THEN 'invierno' ELSE 'primavera' END AS temporada,
      CASE WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(aire|ventilad|calefac|estufa|climat)' THEN 'climatizacion'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(herramient|taladro|amoladora)' THEN 'herramientas'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(led|lámpara|lampara|ilumin|luminaria)' THEN 'iluminacion'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(cámara|camara|seguridad|alarma)' THEN 'seguridad'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(auricular|parlante|tv|televisor|audio)' THEN 'audio_video'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(bici|monopat|moto)' THEN 'movilidad'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(heladera|lavarropa|cocina|electrodom|freidora|termotanque)' THEN 'electrodomesticos'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(solar|panel)' THEN 'energia_solar'
           WHEN concat_ws(' ', r.asunto, r.titulo, r.preheader) ~* '(cable|térmica|termica|electricist|disyunt)' THEN 'material_electrico'
           ELSE 'otra' END AS pista
    FROM ecai.v_campanas_rendimiento r
    WHERE r.entregados >= 50
  ), t AS (
    SELECT b.*, ntile(3) OVER (PARTITION BY grupo ORDER BY tasa_clic_unica) AS tercil FROM base b
  ), rk AS (
    SELECT t.*,
      row_number() OVER (PARTITION BY grupo, pista ORDER BY md5(id || p_muestra)) AS rn_pista,
      row_number() OVER (PARTITION BY grupo, tercil, temporada, segmentada ORDER BY md5(id || p_muestra || 'e')) AS rn_estrato
    FROM t
  ), orden AS (
    SELECT rk.*, row_number() OVER (PARTITION BY grupo ORDER BY least(rn_pista, rn_estrato), rn_pista + rn_estrato, md5(id || p_muestra)) AS pos
    FROM rk
  ), elegidas AS (
    SELECT o.* FROM orden o WHERE o.pos <= COALESCE((p_cupos->>o.grupo)::int, 0)
  )
  INSERT INTO ecai.mc_muestras (muestra, campana_id, estrato, repetir)
  SELECT p_muestra, id, jsonb_build_object('grupo', grupo, 'temporada', temporada, 'segmentada', segmentada, 'tercil_clics', tercil, 'pista_categoria', pista),
         (row_number() OVER (ORDER BY md5(id || p_muestra || 'r'))) <= p_repetir
  FROM elegidas;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN jsonb_build_object('muestra', p_muestra, 'campanas', n, 'repetir', LEAST(p_repetir, n), 'existente', false);
END $$;

-- Campañas de una muestra que todavía no tienen contenido o destinatarios guardados (para leer de Mailchimp).
CREATE OR REPLACE FUNCTION ecai.mc_muestra_pendientes_mailchimp(p_muestra text) RETURNS jsonb
LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('id', m.campana_id,
           'falta_contenido', NOT EXISTS (SELECT 1 FROM ecai.mc_contenidos x WHERE x.campana_id = m.campana_id),
           'falta_destinatarios', NOT EXISTS (SELECT 1 FROM ecai.mc_segmentos_campana s WHERE s.campana_id = m.campana_id))
         ORDER BY m.campana_id), '[]')
  FROM ecai.mc_muestras m
  WHERE m.muestra = p_muestra
    AND (NOT EXISTS (SELECT 1 FROM ecai.mc_contenidos x WHERE x.campana_id = m.campana_id)
      OR NOT EXISTS (SELECT 1 FROM ecai.mc_segmentos_campana s WHERE s.campana_id = m.campana_id));
$$;

-- Lote para clasificar: datos de la campaña, público declarado y contenido (recortado). Sin métricas, para no sesgar al modelo.
CREATE OR REPLACE FUNCTION ecai.mc_muestra_para_clasificar(p_muestra text, p_version integer, p_corrida integer, p_max_caracteres integer DEFAULT 6000)
RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id', c.id, 'asunto', c.asunto, 'preheader', c.datos->'settings'->>'preview_text', 'titulo_interno', c.titulo,
      'fecha', to_char(c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires', 'YYYY-MM-DD'),
      'publico_declarado', COALESCE(sc.descripcion, 'sin dato'),
      'contenido', COALESCE(left(x.texto, p_max_caracteres), 'sin contenido')) ORDER BY c.enviada_en), '[]')
  FROM ecai.mc_muestras m
  JOIN ecai.mc_campanas c ON c.id = m.campana_id
  LEFT JOIN ecai.mc_segmentos_campana sc ON sc.campana_id = c.id
  LEFT JOIN ecai.mc_contenidos x ON x.campana_id = c.id
  WHERE m.muestra = p_muestra AND (p_corrida = 1 OR m.repetir)
    AND NOT EXISTS (SELECT 1 FROM ecai.mc_clasificacion k WHERE k.campana_id = c.id AND k.prompt_version = p_version AND k.corrida = p_corrida);
$$;

-- 7. Vistas para revisar la prueba: resultado por campaña y consistencia entre corridas.
CREATE OR REPLACE VIEW ecai.v_clasificacion_revision AS
SELECT m.muestra, k.prompt_version, k.corrida, c.id AS campana_id,
       to_char(c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires', 'YYYY-MM-DD') AS fecha, c.asunto, c.titulo,
       m.estrato, sc.descripcion AS publico_declarado_texto, k.publico_declarado, k.publico_inferido,
       k.categoria_principal, k.categorias_secundarias, k.ocasion, k.tipo_contenido, k.objetivo, k.formato, k.tematica, k.productos,
       k.confianza, k.confianza_campos, k.ambiguedad, k.justificacion, k.validacion, k.usa_contenido,
       k.modelo, k.prompt_hash, k.tokens_input, k.tokens_output, k.costo_usd,
       r.tasa_clic_unica, r.tasa_baja
FROM ecai.mc_muestras m
JOIN ecai.mc_campanas c ON c.id = m.campana_id
LEFT JOIN ecai.mc_clasificacion k ON k.campana_id = m.campana_id
LEFT JOIN ecai.mc_segmentos_campana sc ON sc.campana_id = m.campana_id
LEFT JOIN ecai.v_campanas_rendimiento r ON r.id = m.campana_id;

CREATE OR REPLACE VIEW ecai.v_clasificacion_consistencia AS
SELECT a.campana_id, a.prompt_version,
       a.categoria_principal = b.categoria_principal AS igual_categoria,
       a.categorias_secundarias @> b.categorias_secundarias AND b.categorias_secundarias @> a.categorias_secundarias AS igual_secundarias,
       a.ocasion = b.ocasion AS igual_ocasion, a.tipo_contenido = b.tipo_contenido AS igual_tipo,
       a.objetivo IS NOT DISTINCT FROM b.objetivo AS igual_objetivo, a.formato = b.formato AS igual_formato,
       a.publico_inferido = b.publico_inferido AS igual_publico,
       abs(a.confianza - b.confianza) AS dif_confianza,
       jsonb_build_object('categoria', a.categoria_principal, 'ocasion', a.ocasion, 'tipo', a.tipo_contenido, 'objetivo', a.objetivo, 'formato', a.formato, 'publico', a.publico_inferido) AS corrida_1,
       jsonb_build_object('categoria', b.categoria_principal, 'ocasion', b.ocasion, 'tipo', b.tipo_contenido, 'objetivo', b.objetivo, 'formato', b.formato, 'publico', b.publico_inferido) AS corrida_2
FROM ecai.mc_clasificacion a
JOIN ecai.mc_clasificacion b ON b.campana_id = a.campana_id AND b.prompt_version = a.prompt_version AND b.corrida = 2
WHERE a.corrida = 1;

-- 8. El clasificador necesita más espacio de salida (razonamiento + JSON más completo).
UPDATE ecai.modelos SET max_tokens_salida = 3000 WHERE rol = 'clasificador' AND max_tokens_salida < 3000;

-- 9. Prompt v2 de clasificación: taxonomía completa, contenido del correo, público declarado separado del inferido, confianza por campo.
DO $p$
DECLARE tax text; sistema text;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v2 taxonomía%') THEN RETURN; END IF;
  SELECT string_agg('- ' || dimension || ': ' || codigos, E'\n' ORDER BY ord) INTO tax FROM (
    SELECT dimension, string_agg(codigo || COALESCE(' (' || descripcion || ')', ''), ', ' ORDER BY codigo) AS codigos,
           array_position(ARRAY['categoria','ocasion','tipo_contenido','objetivo','formato','publico'], dimension) AS ord
    FROM ecai.taxonomia WHERE activo GROUP BY dimension) t;
  sistema := 'Sos analista de email marketing de Electro Misiones, tienda de electricidad, iluminación, climatización, herramientas, tecnología y hogar de Misiones, Argentina. '
    || 'Clasificás una campaña de email usando su asunto, preheader, título interno, fecha, el público que eligió quien la envió (publico_declarado) y el texto completo del correo (contenido). '
    || 'Usá SOLO estos códigos:' || E'\n' || tax || E'\n\n'
    || 'Reglas:' || E'\n'
    || '- categoria_principal: la categoría con más peso en el contenido. categorias_secundarias: otras categorías con productos concretos en el correo (0 a 4, sin repetir la principal). Si ninguna domina, usá multicategoria.' || E'\n'
    || '- publico_inferido: a quién le habla el mensaje según su tono y oferta, aunque se haya enviado a toda la audiencia. No copies el público declarado: inferilo del contenido.' || E'\n'
    || '- ocasion: la fecha comercial que el correo menciona o aprovecha; si no hay ninguna, ninguna.' || E'\n'
    || '- objetivo_comercial usa los códigos de objetivo.' || E'\n'
    || '- productos: hasta 6 productos o marcas mencionados, tal como aparecen.' || E'\n'
    || '- confianza: objeto con valores de 0 a 1 para categoria, ocasion, tipo_contenido, objetivo, formato, publico y global. Bajala si el contenido falta o es ambiguo.' || E'\n'
    || '- ambiguedad: una frase si dudaste entre dos códigos (cuáles y por qué); si no, null.' || E'\n'
    || '- No inventes datos. Si el contenido dice "sin contenido", basate en el resto y bajá la confianza.' || E'\n\n'
    || 'Respondé solo con un objeto JSON con estas claves: categoria_principal, categorias_secundarias, ocasion, tipo_contenido, objetivo_comercial, formato, publico_inferido, tematica (2 a 5 palabras), productos, confianza, ambiguedad, justificacion (una frase).';
  PERFORM ecai.prompt_publicar('clasificacion.campana', 'clasificador', sistema,
    'Campaña:' || E'\n' || repeat(chr(123), 2) || 'campana' || repeat(chr(125), 2),
    '["campana"]', 'v2 taxonomía estable 008: contenido completo, categoría principal y secundarias, público declarado e inferido, confianza por campo');
END $p$;

GRANT SELECT ON ecai.taxonomia, ecai.mc_segmentos_campana, ecai.mc_muestras, ecai.v_clasificacion_revision, ecai.v_clasificacion_consistencia TO ecai_ro;
GRANT SELECT, INSERT, UPDATE ON ecai.taxonomia, ecai.mc_segmentos_campana, ecai.mc_muestras, ecai.mc_contenidos TO ecai_rw;
GRANT SELECT ON ecai.v_clasificacion_revision, ecai.v_clasificacion_consistencia TO ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('008', 'Etapa 2: taxonomía estable, público declarado, contenido y clasificación v2 con consistencia')
ON CONFLICT (version) DO NOTHING;
COMMIT;
