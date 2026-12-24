-- Electro Content AI · Migración 013 · Taxonomía 2.2, prompt v6 y cola de clasificación (aprobados por Gustavo el 2026-12-24)
-- Decisiones de Gustavo sobre los 5 casos de revisión humana:
--  1. categoría principal = la de mayor protagonismo en el contenido, nunca por valor económico;
--  2. perfil: ambos perfiles cuando haya evidencia suficiente; sin evidencia, desconocido;
--  3. formato heredable de campañas equivalentes con evidencia verificable, marcado como inferido;
--  4. ocasión desconocida cuando no haya evidencia suficiente;
--  5. multicategoría sin exigir tres familias de productos.
-- Ajustes menores aprobados: vigencia sin el título interno; «todas las tarjetas» no es medio de pago; multicategoría con frases
-- generales; y la línea del producto (profesional u hogar) se registra aparte del perfil del destinatario.
-- Correcciones pedidas: combos y referencias explícitas al carrito de la tienda online.
-- Cola de clasificación: lotes controlados, sin duplicados, reanudable ante interrupciones y con registro de errores.
-- Muestra de 20 campañas reservadas para la revisión independiente (no se usan para ajustar reglas).
-- Solo datos guardados en Neon. Nada de PrestaShop. Sin llaves dobles literales (ADR-004).
BEGIN;

-- 1. Versión 2.2 de la taxonomía.
INSERT INTO ecai.taxonomia_versiones (version, aprobada_en, aprobada_por, migracion, cambios) VALUES
 ('2.2', '2026-12-24', 'Gustavo', '013', '["línea de producto (profesional, hogar, mixta) separada del perfil del destinatario",
   "perfil: ambos si hay evidencia, desconocido si no","formato heredado de campañas equivalentes, marcado como inferido",
   "ocasión desconocida sin evidencia suficiente","multicategoría sin exigir tres familias; categoría principal por protagonismo, no por valor",
   "«todas las tarjetas» es una condición de pago, no un medio de pago","combos y carrito de la tienda online detectados por regla"]')
ON CONFLICT (version) DO NOTHING;
UPDATE ecai.taxonomia_versiones SET vigente = (version = '2.2');
UPDATE ecai.config SET valor = '"2.2"' WHERE clave = 'taxonomia.version_vigente';

ALTER TABLE ecai.taxonomia_v2 DROP CONSTRAINT IF EXISTS taxonomia_v2_dimension_check;
ALTER TABLE ecai.taxonomia_v2 ADD CONSTRAINT taxonomia_v2_dimension_check CHECK (dimension IN ('categoria','seccion','objetivo','tipo_contenido',
  'formato','nivel_tecnico','perfil','ciclo_vida','comportamiento','mecanismo','alcance','canal','ocasion','vigencia','linea_producto'));

INSERT INTO ecai.taxonomia_v2 (dimension, codigo, nivel, etiqueta, descripcion, aplica_a, orden, desde_version) VALUES
 ('linea_producto','profesional',1,'Línea profesional','productos de instalación o de uso profesional (térmicas, cables, tableros, herramientas de oficio)','campana',1,'2.2'),
 ('linea_producto','hogar',1,'Línea hogar','productos de consumo para el hogar (electrodomésticos, tecnología, iluminación decorativa)','campana',2,'2.2'),
 ('linea_producto','mixta',1,'Mixta','productos de las dos líneas con peso parecido','campana',3,'2.2'),
 ('linea_producto','desconocido',0,'Desconocido','corresponde pero el texto no alcanza para decidir','ambos',9998,'2.2'),
 ('linea_producto','no_aplica',0,'No aplica','la campaña no ofrece productos','ambos',9999,'2.2')
ON CONFLICT (dimension, codigo) DO NOTHING;
UPDATE ecai.taxonomia_v2 SET descripcion = 'productos de dos o más familias de nivel 1 sin que una domine, o un correo que se presenta como de varias familias en general'
WHERE dimension = 'categoria' AND codigo = 'transversal.multicategoria';

-- 2. Columnas nuevas de la clasificación.
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS linea_producto text;
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS formato_origen text NOT NULL DEFAULT 'modelo';
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS formato_referencia text;
DO $c$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mc_clasificacion_v2_formato_origen_chk') THEN
    ALTER TABLE ecai.mc_clasificacion_v2 ADD CONSTRAINT mc_clasificacion_v2_formato_origen_chk CHECK (formato_origen IN ('modelo','inferido'));
  END IF;
END $c$;

-- 3. «Todas las tarjetas» y genéricos parecidos son condiciones de pago, no marcas.
UPDATE ecai.marcas SET estado = 'rechazada', resuelta_en = COALESCE(resuelta_en, now())
WHERE estado = 'propuesta' AND ecai.slug(nombre) ~ '^(todas?_(las_)?tarjetas|tarjetas?(_de_(credito|debito))?(_bancarias)?|todos_los_medios_de_pago)$';

CREATE OR REPLACE FUNCTION ecai.marca_generica_pago(p text) RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT ecai.slug(p) ~ '^(todas?_(las_)?tarjetas(_de_(credito|debito))?|tarjetas?(_de_(credito|debito))?(_bancarias)?|todos_los_medios_de_pago|todos_los_bancos|bancos_adheridos)$'
      OR EXISTS (SELECT 1 FROM ecai.marcas m WHERE m.estado = 'rechazada' AND m.codigo = ecai.slug(p));
$$;

-- 4. Texto para las reglas: asunto (o los asuntos A/B), preheader y contenido; sin el título interno, que suele tener la fecha de envío.
CREATE OR REPLACE FUNCTION ecai.mc_texto_reglas(p_campana text) RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT concat_ws(' ', c.asunto, c.datos->'settings'->>'preview_text', x.texto)
  FROM ecai.mc_campanas c LEFT JOIN ecai.mc_contenidos x ON x.campana_id = c.id WHERE c.id = p_campana;
$$;

-- Asunto efectivo: el asunto, o el primero de los asuntos A/B que quedaron en el contenido.
CREATE OR REPLACE FUNCTION ecai.mc_asunto_efectivo(p_campana text) RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT NULLIF(btrim(COALESCE(NULLIF(c.asunto, ''), substring(x.texto FROM 'Asuntos probados \(A/B\): ([^|' || chr(10) || ']+)'))), '')
  FROM ecai.mc_campanas c LEFT JOIN ecai.mc_contenidos x ON x.campana_id = c.id WHERE c.id = p_campana;
$$;

-- 5. Mecanismos v6: combos explícitos (combo, pack, kit, 2x1, «producto + producto»).
CREATE OR REPLACE FUNCTION ecai.mc_mecanismos_reglas_v6(p_texto text) RETURNS text[]
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN NOT 'combo_pack' = ANY (r)
                   AND COALESCE(p_texto, '') ~* '(\m(2x1|3x2|4x3)\M(?![.,]?\d)|[a-záéíóúñ]{4,}\s\+\s[a-záéíóúñ]{4,})'
              THEN r || 'combo_pack'::text ELSE r END
  FROM (SELECT ecai.mc_mecanismos_reglas_v5(p_texto) AS r) t;
$$;

-- Canal tienda online: referencias explícitas en el cuerpo, asunto o preheader (el pie «Visita nuestra tienda» no cuenta).
CREATE OR REPLACE FUNCTION ecai.mc_canal_online_explicito(p_texto text) RETURNS boolean
LANGUAGE sql IMMUTABLE AS $$
  SELECT regexp_replace(COALESCE(p_texto, ''), 'visita nuestra tienda', '', 'gi')
         ~* '(carrito|tienda online|tienda virtual|compr[aá]\w*\s+(online|en l[ií]nea|en la web|desde (tu casa|la web|el celular))|en nuestra web|nuestro sitio|electromisiones\.com)';
$$;

-- 6. Guardado v6: depura los medios de pago genéricos, guarda con la v5 y completa línea de producto, reglas sin título,
-- combos y canal online explícito.
CREATE OR REPLACE FUNCTION ecai.mc_guardar_clasificacion_v6(p_ejecucion uuid, p_campana text, p_version integer, p_corrida integer,
  p_modelo text, p jsonb, p_meta jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
  q jsonb := p; t text; genericos jsonb := '[]'; reglas jsonb := '[]'; r jsonb; texto text; reg_mec text[]; reg_vig text[];
  k ecai.mc_clasificacion_v2%ROWTYPE; lp text;
BEGIN
  FOREACH t IN ARRAY ARRAY['marcas','entidades_financieras','medios_pago','marca_institucional'] LOOP
    IF jsonb_typeof(p->t) = 'array' THEN
      genericos := genericos || (SELECT COALESCE(jsonb_agg(e), '[]') FROM jsonb_array_elements_text(p->t) e WHERE ecai.marca_generica_pago(e));
      q := jsonb_set(q, ARRAY[t], (SELECT COALESCE(jsonb_agg(e), '[]') FROM jsonb_array_elements_text(p->t) e WHERE NOT ecai.marca_generica_pago(e)));
    END IF;
  END LOOP;
  IF jsonb_array_length(genericos) > 0 THEN
    reglas := reglas || jsonb_build_object('campo', 'medios_pago', 'regla', 'condicion_pago_generica', 'quitado', genericos);
  END IF;

  r := ecai.mc_guardar_clasificacion_v5(p_ejecucion, p_campana, p_version, p_corrida, p_modelo, q, p_meta);
  SELECT * INTO k FROM ecai.mc_clasificacion_v2 WHERE campana_id = p_campana AND prompt_version = p_version AND corrida = p_corrida;

  texto := ecai.mc_texto_reglas(p_campana);
  reg_mec := ecai.mc_mecanismos_reglas_v6(texto);
  reg_vig := ecai.mc_vigencia_reglas(texto);

  -- Combo explícito que el modelo no marcó.
  IF 'combo_pack' = ANY (reg_mec) AND NOT 'combo_pack' = ANY (k.mecanismos) THEN
    k.mecanismos := array_remove(array_remove(k.mecanismos, 'no_aplica'), 'desconocido') || 'combo_pack'::text;
    reglas := reglas || '{"campo":"mecanismos","regla":"combo_explicito","agregado":"combo_pack"}'::jsonb;
  END IF;
  -- Referencia explícita al carrito o a la tienda online que el modelo no marcó.
  IF ecai.mc_canal_online_explicito(texto) AND NOT 'tienda_online' = ANY (k.canales) THEN
    k.canales := array_remove(array_remove(k.canales, 'desconocido'), 'no_aplica') || 'tienda_online'::text;
    reglas := reglas || '{"campo":"canales","regla":"carrito_online_explicito","agregado":"tienda_online"}'::jsonb;
  END IF;

  lp := ecai.tax2_normalizar('linea_producto', p->>'linea_producto');
  IF lp IS NULL THEN lp := 'desconocido'; END IF;

  UPDATE ecai.mc_clasificacion_v2 SET mecanismos = k.mecanismos, canales = k.canales, mecanismos_reglas = reg_mec,
         vigencia_reglas = reg_vig, linea_producto = lp, formato_origen = 'modelo', formato_referencia = NULL,
         reglas_aplicadas = reglas_aplicadas || reglas
  WHERE campana_id = p_campana AND prompt_version = p_version AND corrida = p_corrida;

  RETURN r || jsonb_build_object('reglas', COALESCE(r->'reglas', '[]') || reglas, 'linea_producto', lp);
END $$;

-- 7. Formato heredado (decisión 3): una campaña con formato desconocido toma el formato de campañas equivalentes,
-- es decir con el mismo asunto efectivo, enviadas con menos de 60 días de diferencia y con un único formato conocido.
CREATE OR REPLACE FUNCTION ecai.mc_formato_heredar(p_version integer) RETURNS integer
LANGUAGE plpgsql AS $$
DECLARE n int;
BEGIN
  WITH base AS (
    SELECT k.campana_id, k.corrida, k.formato, k.formato_origen, ecai.slug(ecai.mc_asunto_efectivo(k.campana_id)) AS asunto, c.enviada_en
    FROM ecai.mc_clasificacion_v2 k JOIN ecai.mc_campanas c ON c.id = k.campana_id
    WHERE k.prompt_version = p_version),
  cand AS (
    SELECT d.campana_id, d.corrida, min(e.formato) AS formato, min(e.campana_id) AS referencia, count(DISTINCT e.formato) AS formatos
    FROM base d JOIN base e ON e.asunto = d.asunto AND e.campana_id <> d.campana_id AND e.corrida = 1
      AND e.formato_origen = 'modelo' AND e.formato NOT IN ('desconocido','no_aplica')
      AND abs(extract(epoch FROM e.enviada_en - d.enviada_en)) < 60 * 86400
    WHERE d.formato = 'desconocido' AND d.asunto IS NOT NULL AND length(d.asunto) >= 12
    GROUP BY 1, 2),
  upd AS (
    UPDATE ecai.mc_clasificacion_v2 k SET formato = cand.formato, formato_origen = 'inferido', formato_referencia = cand.referencia,
      reglas_aplicadas = k.reglas_aplicadas || jsonb_build_object('campo', 'formato', 'regla', 'heredado_mismo_asunto', 'referencia', cand.referencia)
    FROM cand WHERE cand.formatos = 1 AND k.campana_id = cand.campana_id AND k.corrida = cand.corrida AND k.prompt_version = p_version
    RETURNING 1)
  SELECT count(*) INTO n FROM upd;
  RETURN n;
END $$;

-- 8. Cola de clasificación: reanudable, sin duplicados, con reintentos limitados y registro de errores.
CREATE TABLE IF NOT EXISTS ecai.mc_cola_clasificacion (
  campana_id     text NOT NULL REFERENCES ecai.mc_campanas(id),
  prompt_version integer NOT NULL,
  corrida        smallint NOT NULL,
  muestra        text NOT NULL,
  estado         text NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente','hecha','fallida')),
  intentos       integer NOT NULL DEFAULT 0,
  reservada_en   timestamptz,
  ultimo_error   text,
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (campana_id, prompt_version, corrida)
);

-- Toma hasta p_n campañas pendientes (corrida 1 de toda la muestra y corrida 2 de las marcadas para repetir).
-- Una reserva vence a los 15 minutos; después de 3 intentos fallidos la campaña queda como fallida y no se reintenta.
CREATE OR REPLACE FUNCTION ecai.mc_cola_tomar(p_muestra text, p_version integer, p_n integer, p_max_caracteres integer DEFAULT 6000)
RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE res jsonb;
BEGIN
  INSERT INTO ecai.mc_cola_clasificacion (campana_id, prompt_version, corrida, muestra, estado)
  SELECT m.campana_id, p_version, cr.corrida, p_muestra,
         CASE WHEN EXISTS (SELECT 1 FROM ecai.mc_clasificacion_v2 k WHERE k.campana_id = m.campana_id AND k.prompt_version = p_version AND k.corrida = cr.corrida)
              THEN 'hecha' ELSE 'pendiente' END
  FROM ecai.mc_muestras m CROSS JOIN (VALUES (1), (2)) cr(corrida)
  WHERE m.muestra = p_muestra AND (cr.corrida = 1 OR m.repetir)
  ON CONFLICT DO NOTHING;
  UPDATE ecai.mc_cola_clasificacion SET estado = 'fallida', actualizado_en = now()
  WHERE prompt_version = p_version AND estado = 'pendiente' AND intentos >= 3 AND reservada_en < now() - interval '15 minutes';
  WITH t AS (
    SELECT q.campana_id, q.corrida FROM ecai.mc_cola_clasificacion q JOIN ecai.mc_campanas c ON c.id = q.campana_id
    WHERE q.prompt_version = p_version AND q.estado = 'pendiente' AND q.intentos < 3
      AND (q.reservada_en IS NULL OR q.reservada_en < now() - interval '15 minutes')
      AND EXISTS (SELECT 1 FROM ecai.mc_muestras m WHERE m.muestra = p_muestra AND m.campana_id = q.campana_id)
    ORDER BY q.corrida, c.enviada_en LIMIT p_n FOR UPDATE OF q SKIP LOCKED),
  u AS (
    UPDATE ecai.mc_cola_clasificacion q SET reservada_en = now(), intentos = q.intentos + 1, actualizado_en = now()
    FROM t WHERE q.campana_id = t.campana_id AND q.corrida = t.corrida AND q.prompt_version = p_version
    RETURNING q.campana_id, q.corrida)
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id', c.id, 'corrida', u.corrida, 'asunto', c.asunto, 'preheader', c.datos->'settings'->>'preview_text', 'titulo_interno', c.titulo,
      'fecha', to_char(c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires', 'YYYY-MM-DD'),
      'publico_declarado', COALESCE(sc.descripcion, 'sin dato'),
      'contenido', COALESCE(left(x.texto, p_max_caracteres), 'sin contenido')) ORDER BY u.corrida, c.enviada_en), '[]')
  INTO res
  FROM u JOIN ecai.mc_campanas c ON c.id = u.campana_id
  LEFT JOIN ecai.mc_segmentos_campana sc ON sc.campana_id = c.id
  LEFT JOIN ecai.mc_contenidos x ON x.campana_id = c.id;
  RETURN res;
END $$;

CREATE OR REPLACE FUNCTION ecai.mc_cola_resultado(p_campana text, p_version integer, p_corrida integer, p_ok boolean, p_error text DEFAULT NULL)
RETURNS text LANGUAGE sql AS $$
  UPDATE ecai.mc_cola_clasificacion SET
    estado = CASE WHEN p_ok THEN 'hecha' WHEN intentos >= 3 THEN 'fallida' ELSE 'pendiente' END,
    reservada_en = CASE WHEN p_ok THEN reservada_en END,
    ultimo_error = CASE WHEN p_ok THEN ultimo_error ELSE left(p_error, 500) END, actualizado_en = now()
  WHERE campana_id = p_campana AND prompt_version = p_version AND corrida = p_corrida
  RETURNING estado;
$$;

CREATE OR REPLACE VIEW ecai.v_cola_clasificacion AS
SELECT muestra, prompt_version, corrida, estado, count(*) AS campanas, sum(intentos) AS intentos,
       count(*) FILTER (WHERE ultimo_error IS NOT NULL) AS con_error, max(actualizado_en) AS ultimo_movimiento
FROM ecai.mc_cola_clasificacion GROUP BY 1, 2, 3, 4;

INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('clasificacion.lote', '{"muestra": "prueba2_30", "por_ejecucion": 12}', 'Muestra que procesa la cola de WF02 y cuántas campañas toma cada ejecución.')
ON CONFLICT (clave) DO NOTHING;

-- 9. Muestras: las 20 reservadas para la revisión independiente (nunca usadas en pruebas ni revisiones) y el histórico completo.
INSERT INTO ecai.mc_muestras (muestra, campana_id, estrato, repetir)
SELECT 'independiente_20', c.id, jsonb_build_object('criterio', 'azar reproducible entre campañas nunca muestreadas ni revisadas'), false
FROM ecai.mc_campanas c
WHERE NOT EXISTS (SELECT 1 FROM ecai.mc_muestras WHERE muestra = 'independiente_20')
  AND NOT EXISTS (SELECT 1 FROM ecai.mc_muestras m WHERE m.campana_id = c.id)
  AND NOT EXISTS (SELECT 1 FROM ecai.mc_revision r WHERE r.campana_id = c.id)
ORDER BY md5(c.id || 'independiente_20') LIMIT 20;

INSERT INTO ecai.mc_muestras (muestra, campana_id, estrato, repetir)
SELECT 'historico_335', c.id, '{"criterio": "todas las campañas guardadas"}', false FROM ecai.mc_campanas c
ON CONFLICT DO NOTHING;

ALTER TABLE ecai.mc_revision DROP CONSTRAINT IF EXISTS mc_revision_revisor_check;
ALTER TABLE ecai.mc_revision ADD CONSTRAINT mc_revision_revisor_check CHECK (revisor IN ('claude','gustavo','claude_ciego'));

-- 10. Prompt v6.
DO $p$
DECLARE s text;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v6 taxonomía 2.2%') THEN RETURN; END IF;
  SELECT sistema INTO s FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v5 taxonomía 2.1%';
  IF s IS NULL THEN RAISE EXCEPTION 'No se encontró el prompt v5'; END IF;
  s := replace(s,
    '- categoria_principal: la de más peso en TODO el correo (cantidad de productos y espacio que ocupan), no solo en el asunto. El asunto solo desempata cuando el contenido está parejo.',
    '- categoria_principal: la de mayor PROTAGONISMO en todo el correo (cantidad de productos y espacio que ocupan), no solo en el asunto y nunca por el precio o valor de los productos. El asunto solo desempata cuando el contenido está parejo. Ejemplo: si hay más ventiladores que aires, ventilación es la principal y aire acondicionado la secundaria.');
  s := replace(s,
    '- transversal.multicategoria solo si hay productos de tres o más categorías de nivel 1 y ninguna domina; con dos, elegí la de más peso como principal y la otra como secundaria.',
    '- transversal.multicategoria cuando hay productos de dos o más familias de nivel 1 y ninguna domina, o cuando el correo se presenta como de varias familias en general (por ejemplo "tecnología y electrodomésticos"); registrá igual las familias en categorias_secundarias. Si una familia domina, usala como principal y las demás como secundarias.');
  s := replace(s,
    'Si son productos de línea profesional pero el texto no se dirige a profesionales, incluí también el perfil consumidor que corresponda (consumidor_hogar o consumidor_proyecto). Si no apunta a nadie en particular, audiencia_general. No copies el público declarado.',
    'Podés poner más de un perfil cuando el texto da evidencia de cada uno. Que el producto sea de línea profesional NO significa que el destinatario sea profesional: eso va en linea_producto. audiencia_general solo si el texto se dirige expresamente a todo el público; si el texto no alcanza para saber a quién le habla, desconocido. No copies el público declarado.' || chr(10)
    || '- linea_producto: profesional (productos de instalación o de oficio), hogar (consumo para la casa), mixta (las dos con peso parecido), desconocido o no_aplica (no ofrece productos). Es una característica del producto, no del destinatario.');
  s := replace(s,
    '- mecanismos (lista): solo los INCENTIVOS comerciales',
    '- formato: si el correo es casi todo imágenes y el texto no alcanza para saber cómo está armado, desconocido (no lo adivines).' || chr(10)
    || '- mecanismos (lista): solo los INCENTIVOS comerciales');
  s := replace(s,
    'Si dice descuentos u ofertas sin porcentaje ni monto, descuento_sin_detalle. no_aplica si no hay ninguno.',
    'Si dice descuentos u ofertas sin porcentaje ni monto, descuento_sin_detalle. combo_pack cuando ofrece productos juntos: combo, pack, kit, 2x1, o productos unidos con + en el asunto (por ejemplo "Heladera + cocina + ventilador"); revisá también los asuntos A/B. no_aplica si no hay ninguno.');
  s := replace(s,
    'medios_pago (lista): tarjetas y billeteras (por ejemplo Naranja X, Viumi, Mercado Pago, MODO, Visa).',
    'medios_pago (lista): tarjetas y billeteras con nombre propio (por ejemplo Naranja X, Viumi, Mercado Pago, MODO, Visa). "Todas las tarjetas" o "tarjetas de crédito" son condiciones de pago, no medios de pago: no las pongas.');
  s := replace(s,
    'Si el correo es casi todo imágenes y ningún texto lo dice, desconocido.',
    'Si el asunto, el preheader o el cuerpo mencionan el carrito, la tienda online, la web o comprar online, tienda_online. Si el correo es casi todo imágenes y ningún texto lo dice, desconocido.');
  s := replace(s,
    'evento_deportivo para Mundial, Copa América o partidos de la Selección. Si no hay, no_aplica.',
    'evento_deportivo para Mundial, Copa América o partidos de la Selección. no_aplica solo si el texto alcanza para ver que no aprovecha ninguna fecha; si el texto insinúa una fecha o temporada pero no la dice con claridad, o el correo es casi todo imágenes, desconocido.');
  s := replace(s, 'perfil, mecanismos, vigencia, marcas, alcance, canales, ocasion), copiada',
                  'perfil, linea_producto, mecanismos, vigencia, marcas, alcance, canales, ocasion), copiada');
  s := replace(s, 'tipo_contenido, formato, nivel_tecnico, perfil_inferido, ciclo_inferido, mecanismos,',
                  'tipo_contenido, formato, nivel_tecnico, perfil_inferido, linea_producto, ciclo_inferido, mecanismos,');
  IF s NOT LIKE '%PROTAGONISMO%' OR s NOT LIKE '%linea_producto: profesional%' OR s NOT LIKE '%combo_pack cuando%'
     OR s NOT LIKE '%condiciones de pago%' OR s NOT LIKE '%mencionan el carrito%' OR s NOT LIKE '%insinúa una fecha%'
     OR s NOT LIKE '%varias familias en general%' OR s NOT LIKE '%perfil_inferido, linea_producto%' OR s NOT LIKE '%casi todo imágenes y el texto no alcanza para saber cómo%' THEN
    RAISE EXCEPTION 'El prompt v6 no quedó completo';
  END IF;
  PERFORM ecai.prompt_publicar('clasificacion.campana', 'clasificador', s,
    'Campaña:' || chr(10) || repeat(chr(123), 2) || 'campana' || repeat(chr(125), 2),
    '["campana"]', 'v6 taxonomía 2.2 013: protagonismo, multicategoría sin 3 familias, perfil con evidencia y línea de producto aparte, formato y ocasión desconocidos sin evidencia, combos, carrito, tarjetas genéricas');
END $p$;

GRANT SELECT, INSERT, UPDATE ON ecai.mc_cola_clasificacion TO ecai_rw;
GRANT SELECT ON ecai.mc_cola_clasificacion, ecai.v_cola_clasificacion TO ecai_ro, ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('013', 'Etapa 2: taxonomía 2.2, prompt v6 y cola de clasificación reanudable')
ON CONFLICT (version) DO NOTHING;
COMMIT;
