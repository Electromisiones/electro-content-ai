-- Electro Content AI · Migración 012 · Taxonomía 2.1 y prompt v5 (aprobados por Gustavo el 2026-12-23)
-- Aplica los 10 casos de referencia y los 7 ajustes de la prueba de 30 campañas, con las 8 modificaciones de Gustavo:
--  1. electricidad e iluminación: ambas categorías (principal y secundaria) cuando corresponda;
--  2. climatización: aire acondicionado y ventilación juntos cuando estén los dos;
--  3. la categoría principal sale del contenido completo, no solo del asunto;
--  4. Reyes con código propio, agrupable con Navidad y fin de año en la temporada de fiestas;
--  5. marcas de producto, entidades financieras, medios de pago y marca institucional por separado;
--  6. incentivos comerciales (mecanismos) separados de sus condiciones de vigencia;
--  7. nivel técnico según la profundidad del contenido, no por las especificaciones;
--  8. fuentes externas para contenido educativo, separadas de lo aprendido de las campañas propias.
-- Solo usa datos guardados en Neon. Nada de PrestaShop. La v2.0 y la clasificación v4 quedan intactas para comparar.
-- Sin llaves dobles literales: las variables del prompt se arman con chr() (ADR-004).
BEGIN;

-- 1. Versionado de la taxonomía.
CREATE TABLE IF NOT EXISTS ecai.taxonomia_versiones (
  version      text PRIMARY KEY,
  aprobada_en  date NOT NULL,
  aprobada_por text NOT NULL,
  migracion    text NOT NULL,
  cambios      jsonb NOT NULL DEFAULT '[]',
  vigente      boolean NOT NULL DEFAULT false
);
INSERT INTO ecai.taxonomia_versiones (version, aprobada_en, aprobada_por, migracion, cambios) VALUES
 ('2.0', '2026-12-21', 'Gustavo', '010', '["13 dimensiones jerárquicas con los 13 ajustes de la propuesta v2"]'),
 ('2.1', '2026-12-23', 'Gustavo', '012', '["vigencia como dimensión aparte de los mecanismos","ocasión reyes y evento_deportivo; grupo temporada_fiestas",
   "mecanismos descuento_sin_detalle y prestamo_personal; oferta_tiempo_limitado pasa a vigencia","nivel técnico por profundidad del contenido",
   "marcas por tipo: producto, entidad financiera, medio de pago, institucional","exclusiones geográficas declaradas",
   "canal: el pie fijo de la plantilla no cuenta como evidencia","categorías: ambas cuando hay electricidad e iluminación o aire y ventilación"]')
ON CONFLICT (version) DO NOTHING;
-- Repetible: si ya existe una versión posterior (013 en adelante), no se vuelve a la 2.1.
UPDATE ecai.taxonomia_versiones SET vigente = (version = '2.1') WHERE NOT EXISTS (SELECT 1 FROM ecai.taxonomia_versiones WHERE version > '2.1');
INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('taxonomia.version_vigente', '"2.1"', 'Versión vigente de la taxonomía (ecai.taxonomia_versiones).')
ON CONFLICT (clave) DO UPDATE SET valor = EXCLUDED.valor WHERE NOT EXISTS (SELECT 1 FROM ecai.taxonomia_versiones WHERE version > '2.1');

ALTER TABLE ecai.taxonomia_v2 ADD COLUMN IF NOT EXISTS desde_version text NOT NULL DEFAULT '2.0';
ALTER TABLE ecai.taxonomia_v2 ADD COLUMN IF NOT EXISTS hasta_version text;
ALTER TABLE ecai.taxonomia_v2 ADD COLUMN IF NOT EXISTS grupo text;
ALTER TABLE ecai.taxonomia_v2 DROP CONSTRAINT IF EXISTS taxonomia_v2_dimension_check;
ALTER TABLE ecai.taxonomia_v2 ADD CONSTRAINT taxonomia_v2_dimension_check CHECK (dimension IN ('categoria','seccion','objetivo','tipo_contenido',
  'formato','nivel_tecnico','perfil','ciclo_vida','comportamiento','mecanismo','alcance','canal','ocasion','vigencia','linea_producto'));

-- 2. Códigos nuevos y cambios de la 2.1.
INSERT INTO ecai.taxonomia_v2 (dimension, codigo, nivel, etiqueta, descripcion, aplica_a, orden, desde_version) VALUES
 ('vigencia','fecha_limite',1,'Hasta una fecha','válida hasta una fecha o entre dos fechas indicadas','campana',1,'2.1'),
 ('vigencia','solo_hoy',1,'Solo por hoy','un día o unas horas','campana',2,'2.1'),
 ('vigencia','ultimos_dias',1,'Últimos días','cuenta regresiva o tiempo limitado sin fecha','campana',3,'2.1'),
 ('vigencia','hasta_agotar_stock',1,'Hasta agotar stock','unidades o stock limitados','campana',4,'2.1'),
 ('vigencia','desconocido',0,'Desconocido','corresponde pero el texto no alcanza para decidir','ambos',9998,'2.1'),
 ('vigencia','no_aplica',0,'No aplica','la dimensión no corresponde a esta campaña','ambos',9999,'2.1'),
 ('ocasion','reyes',1,'Día de Reyes','6 de enero','campana',3,'2.1'),
 ('ocasion','evento_deportivo',1,'Evento deportivo','Mundial, Copa América, partidos de la Selección','campana',14,'2.1'),
 ('mecanismo','descuento_sin_detalle',1,'Descuento sin detalle','dice descuentos u ofertas sin porcentaje ni monto','campana',3,'2.1'),
 ('mecanismo','prestamo_personal',1,'Préstamo o crédito personal',NULL,'campana',12,'2.1')
ON CONFLICT (dimension, codigo) DO NOTHING;

UPDATE ecai.taxonomia_v2 SET etiqueta = 'Fin de año', descripcion = 'año nuevo; Reyes tiene código propio'
WHERE dimension = 'ocasion' AND codigo = 'fin_de_anio';
UPDATE ecai.taxonomia_v2 SET grupo = 'temporada_fiestas' WHERE dimension = 'ocasion' AND codigo IN ('navidad','fin_de_anio','reyes');
UPDATE ecai.taxonomia_v2 SET estado = 'retirado', hasta_version = '2.0', descripcion = 'desde la 2.1 es una condición de vigencia'
WHERE dimension = 'mecanismo' AND codigo = 'oferta_tiempo_limitado';
UPDATE ecai.taxonomia_v2 SET descripcion = v.d FROM (VALUES
  ('basico', 'no explica nada técnico; un catálogo que solo lista especificaciones también es básico'),
  ('intermedio', 'explica para qué sirve algún dato técnico (potencia, consumo, IP) para ayudar a elegir'),
  ('profesional', 'supone oficio y explica instalación, dimensionamiento o normativa usual'),
  ('especializado', 'cálculo, normativa detallada, media tensión o industria')) v(c, d)
WHERE dimension = 'nivel_tecnico' AND codigo = v.c;

-- 3. Marcas por tipo (modificación 5).
ALTER TABLE ecai.marcas ADD COLUMN IF NOT EXISTS tipo text NOT NULL DEFAULT 'producto';
DO $t$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'marcas_tipo_chk') THEN
    ALTER TABLE ecai.marcas ADD CONSTRAINT marcas_tipo_chk CHECK (tipo IN ('producto','entidad_financiera','medio_pago','institucional'));
  END IF;
END $t$;

INSERT INTO ecai.marcas (codigo, nombre, alias, estado, origen, tipo) VALUES
 ('naranja_x','Naranja X',ARRAY['naranja x','naranjax','naranja','tarjeta naranja'],'aprobada','taxonomia_2_1','medio_pago'),
 ('viumi','Viumi',ARRAY['viumi','vi umi','viumi macro'],'aprobada','taxonomia_2_1','medio_pago'),
 ('mercado_pago','Mercado Pago',ARRAY['mercado pago','mercadopago'],'aprobada','taxonomia_2_1','medio_pago'),
 ('modo','MODO',ARRAY['modo'],'aprobada','taxonomia_2_1','medio_pago'),
 ('visa','Visa',ARRAY['visa'],'aprobada','taxonomia_2_1','medio_pago'),
 ('mastercard','Mastercard',ARRAY['mastercard','master card'],'aprobada','taxonomia_2_1','medio_pago'),
 ('banco_macro','Banco Macro',ARRAY['banco macro','macro'],'aprobada','taxonomia_2_1','entidad_financiera'),
 ('banco_nacion','Banco Nación',ARRAY['banco nacion','banco de la nacion argentina','bna'],'aprobada','taxonomia_2_1','entidad_financiera'),
 ('electro_misiones','Electro Misiones',ARRAY['electro misiones','electromisiones'],'aprobada','taxonomia_2_1','institucional')
ON CONFLICT (codigo) DO UPDATE SET tipo = EXCLUDED.tipo, estado = 'aprobada', resuelta_en = COALESCE(ecai.marcas.resuelta_en, now()),
  alias = ARRAY(SELECT DISTINCT x FROM unnest(ecai.marcas.alias || EXCLUDED.alias) x);

-- Une códigos duplicados que propuso la IA en la prueba (naranja y naranja_x, vi_umi y viumi), como la 011 con schneider.
DO $f$
DECLARE r record;
BEGIN
  FOR r IN SELECT * FROM (VALUES ('naranja','naranja_x'), ('vi_umi','viumi')) v(de, a) LOOP
    IF EXISTS (SELECT 1 FROM ecai.marcas WHERE codigo = r.de) THEN
      UPDATE ecai.marcas m SET campanas = ARRAY(SELECT DISTINCT x FROM unnest(m.campanas || d.campanas) x)
      FROM ecai.marcas d WHERE m.codigo = r.a AND d.codigo = r.de;
      UPDATE ecai.mc_clasificacion_v2 SET marcas = ARRAY(SELECT DISTINCT x FROM unnest(array_replace(marcas, r.de, r.a)) x) WHERE r.de = ANY (marcas);
      UPDATE ecai.mc_clasificacion_v2 SET marcas_propuestas = array_remove(marcas_propuestas, r.de) WHERE r.de = ANY (marcas_propuestas);
      DELETE FROM ecai.marcas WHERE codigo = r.de;
    END IF;
  END LOOP;
END $f$;

-- Registra marcas y las separa por el tipo guardado en ecai.marcas (manda sobre lo que diga el modelo).
-- Las desconocidas entran como propuesta con el tipo sugerido, para el resumen semanal.
CREATE OR REPLACE FUNCTION ecai.marcas_registrar_v5(p_campana text, p_marcas jsonb, p_tipo_sugerido text DEFAULT 'producto') RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE v text; c text; t text; out jsonb := '{"producto":[],"entidad_financiera":[],"medio_pago":[],"institucional":[],"propuestas":[]}';
BEGIN
  FOR v IN SELECT btrim(x) FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(p_marcas) = 'array' THEN p_marcas
                                                               WHEN jsonb_typeof(p_marcas) = 'string' THEN jsonb_build_array(p_marcas) ELSE '[]' END) x LOOP
    CONTINUE WHEN v = '' OR ecai.slug(v) IN ('', 'no_aplica', 'desconocido', 'null', 'ninguna');
    c := ecai.marca_normalizar(v);
    IF c IS NULL THEN
      c := ecai.slug(v);
      INSERT INTO ecai.marcas (codigo, nombre, alias, estado, origen, campanas, tipo)
      VALUES (c, v, ARRAY[lower(v)], 'propuesta', 'ia_clasificacion', ARRAY[p_campana], p_tipo_sugerido)
      ON CONFLICT (codigo) DO NOTHING;
    END IF;
    SELECT m.tipo INTO t FROM ecai.marcas m WHERE m.codigo = c;
    IF (SELECT estado FROM ecai.marcas WHERE codigo = c) = 'propuesta' AND NOT out->'propuestas' ? c THEN
      out := jsonb_set(out, '{propuestas}', (out->'propuestas') || to_jsonb(c));
    END IF;
    UPDATE ecai.marcas SET campanas = array_append(campanas, p_campana) WHERE codigo = c AND NOT p_campana = ANY (campanas);
    IF NOT out->t ? c THEN out := jsonb_set(out, ARRAY[t], (out->t) || to_jsonb(c)); END IF;
  END LOOP;
  RETURN out;
END $$;

-- 4. Exclusiones geográficas declaradas (ajuste 6): "todos menos ( Misiones, ...)".
CREATE OR REPLACE FUNCTION ecai.mc_declarado_v3(p_campana text) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE d text; parte text; excl text[] := '{}'; prov text[] := '{}'; g record;
BEGIN
  SELECT sc.descripcion INTO d FROM ecai.mc_segmentos_campana sc WHERE sc.campana_id = p_campana;
  IF d IS NOT NULL THEN
    FOREACH parte IN ARRAY regexp_split_to_array(regexp_replace(d, '^(Segmento|Todas|Cualquiera de): ', ''), ';\s*') LOOP
      CONTINUE WHEN parte !~* '(excluid|todos menos|excepto)';
      excl := excl || btrim(parte);
      FOR g IN SELECT codigo FROM ecai.geografia WHERE tipo = 'provincia' LOOP
        IF ecai.slug(parte) ~ ('(^|_)' || g.codigo || '(_|$)') AND NOT g.codigo = ANY (prov) THEN prov := prov || g.codigo; END IF;
      END LOOP;
    END LOOP;
  END IF;
  RETURN ecai.mc_declarado_v2(p_campana) || jsonb_build_object('provincias_excluidas', to_jsonb(prov), 'exclusiones', to_jsonb(excl));
END $$;

-- 5. Reglas auditables v5: mecanismos (solo incentivos) y vigencia (condiciones de tiempo o stock).
CREATE OR REPLACE FUNCTION ecai.mc_mecanismos_reglas_v5(p_texto text) RETURNS text[]
LANGUAGE sql IMMUTABLE AS $$
  WITH m AS (
    SELECT c, o FROM (VALUES
      (1, 'descuento_porcentaje', '\d{1,2}\s?%'),
      (2, 'descuento_monto', '(\$\s?\d[\d\.]*\s*(off|de descuento)|descuento de \$)'),
      (3, 'descuento_sin_detalle', '(descuentos?|rebajas?)\s+(especiales|exclusiv|incre[ií]bles|imperdibles|en)'),
      (4, 'cuotas_sin_interes', 'cuotas?\s+sin\s+inter'),
      (5, 'envio_gratis', 'env[ií]os?\s+gratis'),
      (6, 'regalo_bonificacion', '(de regalo|te regalamos|bonificad)'),
      (7, 'combo_pack', '\m(combos?|packs?|kits?)\M'),
      (8, 'cupon_codigo', '(\mcup[oó]n|c[oó]digo de descuento|us[aá] el c[oó]digo)'),
      (9, 'plan_canje', 'plan\s+canje'),
      (10, 'financiacion_bancaria', '(\mbanco|bancari|mercado pago|billetera|tarjetas? naranja)'),
      (11, 'sorteo', '(sorteo|sorteamos|particip[aá]\s+y\s+gan|concurso)'),
      (12, 'prestamo_personal', '(pr[eé]stamos?\s+personal|cr[eé]ditos?\s+personal)')
    ) AS r(o, c, re) WHERE COALESCE(p_texto, '') ~* r.re)
  SELECT COALESCE(array_agg(c ORDER BY o), '{}') FROM m
  WHERE NOT (c = 'descuento_sin_detalle' AND EXISTS (SELECT 1 FROM m m2 WHERE m2.c IN ('descuento_porcentaje','descuento_monto')));
$$;

CREATE OR REPLACE FUNCTION ecai.mc_vigencia_reglas(p_texto text) RETURNS text[]
LANGUAGE sql IMMUTABLE AS $$
  SELECT COALESCE(array_agg(c ORDER BY o), '{}') FROM (VALUES
    (1, 'fecha_limite', '(hasta el \d{1,2}|del \d{1,2} al \d{1,2}|\d{1,2}/\d{1,2}|antes del \d{1,2}|v[aá]lid[oa] hasta|al \d{1,2} de [a-z]+)'),
    (2, 'solo_hoy', '(s[oó]lo\s+(por\s+)?hoy|hoy es el d[ií]a|por \d+ horas|[uú]ltimas horas)'),
    (3, 'ultimos_dias', '([uú]ltimos d[ií]as|quedan pocos d[ií]as|por tiempo limitado|antes de que (se acabe|terminen))'),
    (4, 'hasta_agotar_stock', '(hasta agotar|[uú]ltimas unidades|stock limitado)')
  ) AS r(o, c, re)
  WHERE COALESCE(p_texto, '') ~* r.re;
$$;

-- 6. Columnas nuevas de la clasificación (la v4 las deja vacías).
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS taxonomia_version text;
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS vigencia text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS vigencia_reglas text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS entidades_financieras text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS medios_pago text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS marcas_institucionales text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS provincias_excluidas text[] NOT NULL DEFAULT '{}';
ALTER TABLE ecai.mc_clasificacion_v2 ADD COLUMN IF NOT EXISTS reglas_aplicadas jsonb NOT NULL DEFAULT '[]';

-- 7. Guardado v5: normaliza, separa marcas por tipo, aplica la regla del pie de página y registra exclusiones.
CREATE OR REPLACE FUNCTION ecai.mc_guardar_clasificacion_v5(p_ejecucion uuid, p_campana text, p_version integer, p_corrida integer,
  p_modelo text, p jsonb, p_meta jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
  val jsonb := '[]'; reglas jsonb := '[]'; l jsonb; x text; i int;
  dims constant text[] := ARRAY['categoria','seccion','objetivo','objetivo','tipo_contenido','formato','nivel_tecnico','alcance','ocasion'];
  claves constant text[] := ARRAY['categoria_principal','seccion_inferida','objetivo_principal','objetivo_secundario','tipo_contenido','formato','nivel_tecnico','alcance','ocasion'];
  listas constant text[] := ARRAY['perfil','ciclo_vida','mecanismo','canal','vigencia'];
  claves_l constant text[] := ARRAY['perfil_inferido','ciclo_inferido','mecanismos','canales','vigencia'];
  v text[] := '{}'; secs text[]; lv text[]; perfil text[]; ciclo text[]; mec text[]; canal text[]; vig text[];
  m jsonb := '{"producto":[],"entidad_financiera":[],"medio_pago":[],"institucional":[],"propuestas":[]}'; m1 jsonb; t text;
  geo jsonb; decl jsonb; texto text; tv text;
  conf jsonb := CASE WHEN jsonb_typeof(p->'confianza') = 'object' THEN p->'confianza' ELSE '{}' END;
  ev jsonb := CASE WHEN jsonb_typeof(p->'evidencia') = 'object' THEN p->'evidencia' ELSE '{}' END;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ecai.mc_campanas WHERE id = p_campana) THEN RAISE EXCEPTION 'Campaña inexistente: %', p_campana; END IF;
  FOR i IN 1..array_length(dims, 1) LOOP
    x := ecai.tax2_normalizar(dims[i], p->>claves[i]);
    IF claves[i] = 'objetivo_secundario' AND (p->>claves[i] IS NULL OR p->>claves[i] = '') THEN x := 'no_aplica'; END IF;
    IF x IS NULL THEN val := val || jsonb_build_object('campo', claves[i], 'valor', p->>claves[i]); x := 'desconocido'; END IF;
    v := v || x;
  END LOOP;
  IF v[4] = v[3] THEN v[4] := 'no_aplica'; END IF;
  l := ecai.tax2_normalizar_lista('categoria', p->'categorias_secundarias', v[1]);
  secs := array_remove(array_remove(ARRAY(SELECT jsonb_array_elements_text(l->'ok')), 'desconocido'), 'no_aplica');
  val := val || (SELECT COALESCE(jsonb_agg(jsonb_build_object('campo','categorias_secundarias','valor',e)), '[]') FROM jsonb_array_elements_text(l->'invalidos') e);
  FOR i IN 1..array_length(listas, 1) LOOP
    l := ecai.tax2_normalizar_lista(listas[i], p->claves_l[i]);
    lv := ARRAY(SELECT jsonb_array_elements_text(l->'ok'));
    val := val || (SELECT COALESCE(jsonb_agg(jsonb_build_object('campo', claves_l[i], 'valor', e)), '[]') FROM jsonb_array_elements_text(l->'invalidos') e);
    IF lv = '{}' THEN lv := ARRAY['desconocido']; END IF;
    CASE i WHEN 1 THEN perfil := lv; WHEN 2 THEN ciclo := lv; WHEN 3 THEN mec := lv; WHEN 4 THEN canal := lv; ELSE vig := lv; END CASE;
  END LOOP;

  SELECT concat_ws(' ', c.asunto, c.datos->'settings'->>'preview_text', c.titulo, x2.texto) INTO texto
  FROM ecai.mc_campanas c LEFT JOIN ecai.mc_contenidos x2 ON x2.campana_id = c.id WHERE c.id = p_campana;

  -- Canal: el enlace fijo "Ver todas las sucursales" del pie no es evidencia de venta en sucursal.
  IF 'sucursal_fisica' = ANY (canal)
     AND NOT regexp_replace(COALESCE(texto, ''), 'ver todas las sucursales', '', 'gi') ~* '(sucursal|nuestros? locales|en el local|retir[aá]\s+en)' THEN
    canal := array_remove(canal, 'sucursal_fisica');
    reglas := reglas || '{"campo":"canales","regla":"pie_sucursales","quitado":"sucursal_fisica"}'::jsonb;
    IF canal = '{}' THEN canal := ARRAY['desconocido']; END IF;
  END IF;

  -- Marcas por tipo: el tipo guardado en ecai.marcas manda sobre la lista en la que las puso el modelo.
  FOREACH t IN ARRAY ARRAY['marcas','entidades_financieras','medios_pago','marca_institucional'] LOOP
    m1 := ecai.marcas_registrar_v5(p_campana, p->t, CASE t WHEN 'marcas' THEN 'producto' WHEN 'entidades_financieras' THEN 'entidad_financiera'
                                                          WHEN 'medios_pago' THEN 'medio_pago' ELSE 'institucional' END);
    m := jsonb_build_object(
      'producto', (SELECT COALESCE(jsonb_agg(DISTINCT e), '[]') FROM jsonb_array_elements_text((m->'producto') || (m1->'producto')) e),
      'entidad_financiera', (SELECT COALESCE(jsonb_agg(DISTINCT e), '[]') FROM jsonb_array_elements_text((m->'entidad_financiera') || (m1->'entidad_financiera')) e),
      'medio_pago', (SELECT COALESCE(jsonb_agg(DISTINCT e), '[]') FROM jsonb_array_elements_text((m->'medio_pago') || (m1->'medio_pago')) e),
      'institucional', (SELECT COALESCE(jsonb_agg(DISTINCT e), '[]') FROM jsonb_array_elements_text((m->'institucional') || (m1->'institucional')) e),
      'propuestas', (SELECT COALESCE(jsonb_agg(DISTINCT e), '[]') FROM jsonb_array_elements_text((m->'propuestas') || (m1->'propuestas')) e));
    IF t = 'marcas' AND jsonb_array_length(m1->'producto') < (SELECT count(*) FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(p->'marcas') = 'array' THEN p->'marcas' ELSE '[]' END) z WHERE btrim(z) <> '') THEN
      reglas := reglas || jsonb_build_object('campo', 'marcas', 'regla', 'tipo_de_marca', 'movidas',
        (m1->'entidad_financiera') || (m1->'medio_pago') || (m1->'institucional'));
    END IF;
  END LOOP;

  geo := ecai.geografia_normalizar(CASE WHEN jsonb_typeof(p->'geografia') = 'object' THEN p->'geografia' ELSE '{}' END);
  decl := ecai.mc_declarado_v3(p_campana);
  SELECT valor #>> '{}' INTO tv FROM ecai.config WHERE clave = 'taxonomia.version_vigente';

  INSERT INTO ecai.mc_clasificacion_v2 (campana_id, prompt_version, corrida, categoria_principal, categorias_secundarias, seccion_inferida,
      objetivo_principal, objetivo_secundario, tipo_contenido, formato, nivel_tecnico, perfil_inferido, perfil_declarado, ciclo_inferido,
      ciclo_declarado, comportamiento_declarado, mecanismos, mecanismos_reglas, marcas, marcas_propuestas, alcance, geografia,
      provincias_declaradas, canales, ocasion, tematica, productos, confianza, confianza_global, evidencia, evidencia_verificada,
      ambiguedad, justificacion, validacion, usa_contenido, modelo, prompt_hash, tokens_input, tokens_output, costo_usd, ejecucion_id,
      taxonomia_version, vigencia, vigencia_reglas, entidades_financieras, medios_pago, marcas_institucionales, provincias_excluidas, reglas_aplicadas)
  VALUES (p_campana, p_version, p_corrida, v[1], secs, v[2], v[3], v[4], v[5], v[6], v[7], perfil,
      ARRAY(SELECT jsonb_array_elements_text(decl->'perfil')), ciclo, ARRAY(SELECT jsonb_array_elements_text(decl->'ciclo_vida')),
      ARRAY(SELECT jsonb_array_elements_text(decl->'comportamiento')), mec, ecai.mc_mecanismos_reglas_v5(texto),
      ARRAY(SELECT jsonb_array_elements_text(m->'producto')), ARRAY(SELECT jsonb_array_elements_text(m->'propuestas')),
      v[8], geo, ARRAY(SELECT jsonb_array_elements_text(decl->'provincias')), canal, v[9], p->>'tematica',
      COALESCE(ARRAY(SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(p->'productos') = 'array' THEN p->'productos' ELSE '[]' END)), '{}'),
      conf, LEAST(GREATEST((CASE WHEN jsonb_typeof(conf->'global') = 'number' THEN (conf->>'global')::numeric END), 0), 1),
      ev, ecai.mc_verificar_evidencia(p_campana, ev), NULLIF(p->>'ambiguedad', ''), p->>'justificacion', val,
      COALESCE((p_meta->>'usa_contenido')::boolean, false), p_modelo, p_meta->>'prompt_hash',
      (p_meta->>'tokens_input')::int, (p_meta->>'tokens_output')::int, (p_meta->>'costo_usd')::numeric, p_ejecucion,
      tv, vig, ecai.mc_vigencia_reglas(texto), ARRAY(SELECT jsonb_array_elements_text(m->'entidad_financiera')),
      ARRAY(SELECT jsonb_array_elements_text(m->'medio_pago')), ARRAY(SELECT jsonb_array_elements_text(m->'institucional')),
      ARRAY(SELECT jsonb_array_elements_text(decl->'provincias_excluidas')), reglas)
  ON CONFLICT (campana_id, prompt_version, corrida) DO UPDATE SET
    categoria_principal = EXCLUDED.categoria_principal, categorias_secundarias = EXCLUDED.categorias_secundarias,
    seccion_inferida = EXCLUDED.seccion_inferida, objetivo_principal = EXCLUDED.objetivo_principal, objetivo_secundario = EXCLUDED.objetivo_secundario,
    tipo_contenido = EXCLUDED.tipo_contenido, formato = EXCLUDED.formato, nivel_tecnico = EXCLUDED.nivel_tecnico,
    perfil_inferido = EXCLUDED.perfil_inferido, perfil_declarado = EXCLUDED.perfil_declarado, ciclo_inferido = EXCLUDED.ciclo_inferido,
    ciclo_declarado = EXCLUDED.ciclo_declarado, comportamiento_declarado = EXCLUDED.comportamiento_declarado,
    mecanismos = EXCLUDED.mecanismos, mecanismos_reglas = EXCLUDED.mecanismos_reglas, marcas = EXCLUDED.marcas,
    marcas_propuestas = EXCLUDED.marcas_propuestas, alcance = EXCLUDED.alcance, geografia = EXCLUDED.geografia,
    provincias_declaradas = EXCLUDED.provincias_declaradas, canales = EXCLUDED.canales, ocasion = EXCLUDED.ocasion,
    tematica = EXCLUDED.tematica, productos = EXCLUDED.productos, confianza = EXCLUDED.confianza, confianza_global = EXCLUDED.confianza_global,
    evidencia = EXCLUDED.evidencia, evidencia_verificada = EXCLUDED.evidencia_verificada, ambiguedad = EXCLUDED.ambiguedad,
    justificacion = EXCLUDED.justificacion, validacion = EXCLUDED.validacion, usa_contenido = EXCLUDED.usa_contenido,
    modelo = EXCLUDED.modelo, prompt_hash = EXCLUDED.prompt_hash, tokens_input = EXCLUDED.tokens_input,
    tokens_output = EXCLUDED.tokens_output, costo_usd = EXCLUDED.costo_usd, ejecucion_id = EXCLUDED.ejecucion_id,
    taxonomia_version = EXCLUDED.taxonomia_version, vigencia = EXCLUDED.vigencia, vigencia_reglas = EXCLUDED.vigencia_reglas,
    entidades_financieras = EXCLUDED.entidades_financieras, medios_pago = EXCLUDED.medios_pago,
    marcas_institucionales = EXCLUDED.marcas_institucionales, provincias_excluidas = EXCLUDED.provincias_excluidas,
    reglas_aplicadas = EXCLUDED.reglas_aplicadas, creado_en = now();
  RETURN jsonb_build_object('campana', p_campana, 'version', p_version, 'corrida', p_corrida, 'validacion', val, 'reglas', reglas,
    'marcas', m, 'geografia_propuesta', geo->'propuestas', 'provincias_excluidas', decl->'provincias_excluidas',
    'evidencia_verificada', ecai.mc_verificar_evidencia(p_campana, ev));
END $$;

-- 8. Vistas: consistencia con los campos nuevos y porcentaje de desconocidos y no aplicables por versión.
-- Vista nueva (la de la 010 queda igual para que esa migración siga siendo repetible).
CREATE OR REPLACE VIEW ecai.v_clasificacion_v2_consistencia_v5 AS
SELECT a.campana_id, a.prompt_version,
       a.categoria_principal = b.categoria_principal AS igual_categoria,
       a.categorias_secundarias @> b.categorias_secundarias AND b.categorias_secundarias @> a.categorias_secundarias AS igual_secundarias,
       a.seccion_inferida = b.seccion_inferida AS igual_seccion,
       a.objetivo_principal = b.objetivo_principal AS igual_objetivo,
       a.tipo_contenido = b.tipo_contenido AS igual_tipo,
       a.formato = b.formato AS igual_formato,
       a.nivel_tecnico = b.nivel_tecnico AS igual_nivel,
       a.perfil_inferido @> b.perfil_inferido AND b.perfil_inferido @> a.perfil_inferido AS igual_perfil,
       a.mecanismos @> b.mecanismos AND b.mecanismos @> a.mecanismos AS igual_mecanismos,
       a.marcas @> b.marcas AND b.marcas @> a.marcas AS igual_marcas,
       a.alcance = b.alcance AS igual_alcance,
       a.canales @> b.canales AND b.canales @> a.canales AS igual_canales,
       a.ocasion = b.ocasion AS igual_ocasion,
       abs(a.confianza_global - b.confianza_global) AS dif_confianza,
       a.vigencia @> b.vigencia AND b.vigencia @> a.vigencia AS igual_vigencia,
       a.medios_pago @> b.medios_pago AND b.medios_pago @> a.medios_pago AS igual_medios_pago
FROM ecai.mc_clasificacion_v2 a
JOIN ecai.mc_clasificacion_v2 b ON b.campana_id = a.campana_id AND b.prompt_version = a.prompt_version AND b.corrida = 2
WHERE a.corrida = 1;

CREATE OR REPLACE VIEW ecai.v_clasificacion_v2_especiales AS
SELECT k.prompt_version, d.campo, count(*) AS valores,
       round(100.0 * count(*) FILTER (WHERE d.valor = 'desconocido') / count(*), 1) AS pct_desconocido,
       round(100.0 * count(*) FILTER (WHERE d.valor = 'no_aplica') / count(*), 1) AS pct_no_aplica
FROM ecai.mc_clasificacion_v2 k
CROSS JOIN LATERAL (VALUES ('categoria_principal', k.categoria_principal), ('seccion_inferida', k.seccion_inferida),
  ('objetivo_principal', k.objetivo_principal), ('tipo_contenido', k.tipo_contenido), ('formato', k.formato),
  ('nivel_tecnico', k.nivel_tecnico), ('perfil_inferido', k.perfil_inferido[1]), ('mecanismos', k.mecanismos[1]),
  ('alcance', k.alcance), ('canales', k.canales[1]), ('ocasion', k.ocasion), ('vigencia', NULLIF(k.vigencia[1], ''))) d(campo, valor)
WHERE k.corrida = 1 AND d.valor IS NOT NULL
GROUP BY 1, 2;

-- 9. Fuentes externas para contenido educativo (modificación 8): lo aprendido se marca por fuente (la columna origen ya indica quién lo propuso).
ALTER TABLE ecai.memoria ADD COLUMN IF NOT EXISTS fuente_conocimiento text NOT NULL DEFAULT 'campanas_propias';
DO $o$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'memoria_fuente_chk') THEN
    ALTER TABLE ecai.memoria ADD CONSTRAINT memoria_fuente_chk CHECK (fuente_conocimiento IN ('campanas_propias','fuente_externa','mixto'));
  END IF;
END $o$;
INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('contenido_educativo.fuentes_externas', '{"estado": "aprobado", "aprobado_en": "2026-12-23", "aprobado_por": "Gustavo", "regla": "el conocimiento externo se guarda con fuente_conocimiento fuente_externa y nunca se mezcla con lo aprendido de las campañas propias"}',
  'Uso de fuentes externas para desarrollar y evaluar contenido educativo (aprobado; se implementa en la etapa de planificación).')
ON CONFLICT (clave) DO NOTHING;

-- 10. Prompt v5.
DO $p$
DECLARE tax text; cats text; sistema text;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v5 taxonomía 2.1%') THEN RETURN; END IF;
  SELECT string_agg(p.codigo || ': ' || (SELECT string_agg(h.codigo || COALESCE(' (' || h.descripcion || ')', ''), ', ' ORDER BY h.orden)
                                          FROM ecai.taxonomia_v2 h WHERE h.dimension = 'categoria' AND h.padre = p.codigo), E'\n' ORDER BY p.orden)
    INTO cats FROM ecai.taxonomia_v2 p WHERE p.dimension = 'categoria' AND p.nivel = 1;
  SELECT string_agg('- ' || dimension || ': ' || codigos, E'\n' ORDER BY ord) INTO tax FROM (
    SELECT dimension, string_agg(codigo || COALESCE(' (' || descripcion || ')', ''), ', ' ORDER BY orden) AS codigos,
           array_position(ARRAY['seccion','objetivo','tipo_contenido','formato','nivel_tecnico','perfil','ciclo_vida','mecanismo','vigencia','alcance','canal','ocasion'], dimension) AS ord
    FROM ecai.taxonomia_v2 WHERE estado <> 'retirado' AND nivel <> 0
      AND dimension IN ('seccion','objetivo','tipo_contenido','formato','nivel_tecnico','perfil','ciclo_vida','mecanismo','vigencia','alcance','canal','ocasion')
    GROUP BY dimension) t;
  sistema := 'Sos analista editorial de Electro Misiones, tienda de Misiones, Argentina, que quiere ser referente nacional en electricidad. '
    || 'Describís una campaña de email ya enviada. Tu tarea es describir, no evaluar: no sabés cómo le fue a la campaña ni importa.' || E'\n'
    || 'Datos: asunto, preheader, título interno, fecha, destinatarios elegidos por quien la envió (publico_declarado) y texto completo del correo (contenido).' || E'\n\n'
    || 'Categorías (usá SIEMPRE el código de nivel 2, por ejemplo electricidad.proteccion; si solo sabés el nivel 1, usá su .general):' || E'\n' || cats || E'\n\n'
    || 'Otras dimensiones (usá solo estos códigos):' || E'\n' || tax || E'\n\n'
    || 'En todas las dimensiones podés usar desconocido (corresponde pero el texto no alcanza para decidir) o no_aplica (la dimensión no corresponde a esta campaña). No son lo mismo.' || E'\n\n'
    || 'Reglas:' || E'\n'
    || '- categoria_principal: la de más peso en TODO el correo (cantidad de productos y espacio que ocupan), no solo en el asunto. El asunto solo desempata cuando el contenido está parejo.' || E'\n'
    || '- categorias_secundarias: todas las demás categorías con productos concretos (0 a 4). Si el correo tiene electricidad e iluminación, o aire acondicionado y ventilación, registrá las dos: una como principal y la otra como secundaria.' || E'\n'
    || '- transversal.multicategoria solo si hay productos de tres o más categorías de nivel 1 y ninguna domina; con dos, elegí la de más peso como principal y la otra como secundaria.' || E'\n'
    || '- seccion_inferida: a cuál de las 9 secciones editoriales se PARECE el correo, aunque en su momento no existían. Una oferta pura es beneficios_electro. Correos de carrito o permiso: no_aplica.' || E'\n'
    || '- objetivo_principal y objetivo_secundario (no_aplica si no hay un segundo objetivo claro).' || E'\n'
    || '- tipo_contenido, formato y seccion_inferida son cosas distintas: qué es el mensaje, cómo está armado y a qué sección se parece.' || E'\n'
    || '- formato prueba_producto, caso_practico, entrevista o historia SOLO si el correo muestra una prueba, un caso o una persona reales.' || E'\n'
    || '- nivel_tecnico: según la PROFUNDIDAD del contenido, es decir cuánto explica, no cuántas especificaciones lista. Un catálogo que solo enumera especificaciones (watts, amperes, pulgadas, litros) es basico. intermedio solo si explica para qué sirve un dato técnico; profesional solo si explica instalación, dimensionamiento o normativa.' || E'\n'
    || '- perfil_inferido (lista): a quién le habla el texto. Separá electricista, instalador y contratista_obra solo si el texto lo permite; si habla a profesionales en general, profesional_sin_distinguir. Si son productos de línea profesional pero el texto no se dirige a profesionales, incluí también el perfil consumidor que corresponda (consumidor_hogar o consumidor_proyecto). Si no apunta a nadie en particular, audiencia_general. No copies el público declarado.' || E'\n'
    || '- ciclo_inferido (lista): solo si el texto apunta a un momento del cliente (bienvenida, carrito, reactivación); si no, no_aplica.' || E'\n'
    || '- No clasifiques comportamiento comercial: sale de los segmentos, no del texto.' || E'\n'
    || '- mecanismos (lista): solo los INCENTIVOS comerciales, es decir qué gana el cliente (descuento, cuotas, envío, regalo, combo, cupón, canje, promoción bancaria, préstamo, sorteo). Si dice descuentos u ofertas sin porcentaje ni monto, descuento_sin_detalle. no_aplica si no hay ninguno.' || E'\n'
    || '- vigencia (lista): las CONDICIONES de tiempo o stock del incentivo (fecha_limite, solo_hoy, ultimos_dias, hasta_agotar_stock). No son mecanismos. no_aplica si el correo no pone ninguna condición.' || E'\n'
    || '- marcas (lista): SOLO marcas de los productos ofrecidos, tal como aparecen, sin inventar. No pongas acá medios de pago, bancos ni a Electro Misiones.' || E'\n'
    || '- entidades_financieras (lista): bancos y financieras nombrados (por ejemplo Banco Macro). medios_pago (lista): tarjetas y billeteras (por ejemplo Naranja X, Viumi, Mercado Pago, MODO, Visa). marca_institucional (lista): Electro Misiones si el correo la usa como marca propia. Listas vacías si no hay.' || E'\n'
    || '- alcance y geografia: objeto con provincias, localidades y sucursales mencionadas en el texto (listas, pueden ir vacías). Si no hay mención geográfica y es venta online, online_sin_restriccion. Si publico_declarado excluye provincias (por ejemplo "todos menos Misiones"), no las pongas como alcance: la exclusión se registra aparte.' || E'\n'
    || '- canales (lista): canales de venta o contacto que el CUERPO del correo ofrece. El pie fijo de la plantilla (Ver todas las sucursales, Visita nuestra tienda, casa central, desuscribirme) NO cuenta. sucursal_fisica solo si el texto invita a comprar o retirar en una sucursal o local. Si el correo es casi todo imágenes y ningún texto lo dice, desconocido.' || E'\n'
    || '- ocasion: la fecha comercial que el correo aprovecha. navidad, fin_de_anio (año nuevo) y reyes (6 de enero) son códigos distintos. evento_deportivo para Mundial, Copa América o partidos de la Selección. Si no hay, no_aplica.' || E'\n'
    || '- productos: hasta 6 productos mencionados, tal como aparecen.' || E'\n'
    || '- evidencia: objeto con una cita por campo (categoria, seccion, objetivo, tipo_contenido, formato, nivel_tecnico, perfil, mecanismos, vigencia, marcas, alcance, canales, ocasion), copiada EXACTAMENTE del asunto, preheader, título o contenido, de 3 a 15 palabras, sin cambiar ni una letra. Si ningún texto respalda el campo, null.' || E'\n'
    || '- confianza: objeto de 0 a 1 por campo (categoria, seccion, objetivo, tipo_contenido, formato, nivel_tecnico, perfil, mecanismos, vigencia, marcas, alcance, canales, ocasion) y global. Bajala si dudás o falta contenido.' || E'\n'
    || '- ambiguedad: una frase si dudaste entre dos códigos (cuáles y por qué); si no, null.' || E'\n'
    || '- No inventes datos. Si el contenido dice "sin contenido", basate en el resto y bajá la confianza.' || E'\n\n'
    || 'Respondé solo con un objeto JSON con estas claves: categoria_principal, categorias_secundarias, seccion_inferida, objetivo_principal, objetivo_secundario, '
    || 'tipo_contenido, formato, nivel_tecnico, perfil_inferido, ciclo_inferido, mecanismos, vigencia, marcas, entidades_financieras, medios_pago, marca_institucional, '
    || 'alcance, geografia, canales, ocasion, tematica (2 a 5 palabras), productos, evidencia, confianza, ambiguedad, justificacion (una frase).';
  PERFORM ecai.prompt_publicar('clasificacion.campana', 'clasificador', sistema,
    'Campaña:' || E'\n' || repeat(chr(123), 2) || 'campana' || repeat(chr(125), 2),
    '["campana"]', 'v5 taxonomía 2.1 012: vigencia aparte, marcas por tipo, categorías por contenido completo, nivel técnico por profundidad, canal sin pie, reyes y evento deportivo');
END $p$;

GRANT SELECT ON ecai.taxonomia_versiones, ecai.v_clasificacion_v2_consistencia_v5, ecai.v_clasificacion_v2_especiales TO ecai_ro, ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('012', 'Etapa 2: taxonomía 2.1 (8 modificaciones de Gustavo) y prompt v5')
ON CONFLICT (version) DO NOTHING;
COMMIT;
