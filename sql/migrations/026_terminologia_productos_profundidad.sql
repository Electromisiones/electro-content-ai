-- 026 · Ajustes pedidos por Gustavo tras la Fase C (2026-12-30)
-- 1. Diccionario configurable y versionado de sinónimos argentinos (terminologia.sinonimos): queda PROPUESTO para que Gustavo lo apruebe.
--    Se amplía con nuevas versiones (desde la interfaz, por instrucción en lenguaje natural o propuesta directa).
-- 2. La búsqueda de productos usa el diccionario (en modo prueba, también la versión propuesta).
-- 3. Con intensidad comercial 2 o 3 el redactor evalúa cada producto recibido y justifica incluirlo o excluirlo (prompts v4 y v3).
-- 4. Profundidad por defecto por público: consumidores 2/5 (propuesta; el encargo puede pedir más).

INSERT INTO ecai.parametros_catalogo (clave, nombre, grupo, clase, usado_por, pedido_17, descripcion) VALUES
 ('terminologia.sinonimos','Diccionario de sinónimos','editorial','estrategico','{investigador,redactor,revisor_editorial,productos}',false,
  'Términos técnicos, comerciales y regionales de Argentina. Se usa para buscar productos y fuentes y para escribir como se habla acá.')
ON CONFLICT (clave) DO UPDATE SET nombre = EXCLUDED.nombre, usado_por = EXCLUDED.usado_por, descripcion = EXCLUDED.descripcion;

CREATE OR REPLACE FUNCTION ecai.parametro_validar(p_clave text, p_valor jsonb) RETURNS void LANGUAGE plpgsql STABLE AS $$
DECLARE R jsonb := ecai.restricciones_inviolables(); k text; v jsonb; x text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ecai.parametros_catalogo WHERE clave = p_clave) THEN
    RAISE EXCEPTION 'Parámetro desconocido: % (no está en el catálogo)', p_clave USING ERRCODE = 'check_violation';
  END IF;
  IF jsonb_typeof(p_valor) <> 'object' THEN RAISE EXCEPTION 'El valor de % debe ser un objeto JSON', p_clave USING ERRCODE = 'check_violation'; END IF;
  CASE p_clave
  WHEN 'correccion.limites' THEN
    IF COALESCE((p_valor->>'max_rondas_correccion')::numeric, 0) NOT BETWEEN 0 AND (R->'techos'->>'max_rondas_correccion')::numeric
       OR COALESCE((p_valor->>'max_usd_por_contenido')::numeric, 0) NOT BETWEEN 0 AND (R->'techos'->>'max_usd_por_contenido')::numeric
       OR COALESCE((p_valor->>'umbral_promedio_editorial')::numeric, 4) NOT BETWEEN 1 AND 5 THEN
      RAISE EXCEPTION 'correccion.limites supera los techos inviolables %', R->'techos' USING ERRCODE = 'check_violation';
    END IF;
  WHEN 'publicacion.revision_tecnica' THEN
    IF NOT (COALESCE(p_valor->'obligatoria_para', '[]') ?& ARRAY['seguridad eléctrica','normativa','dimensionamiento'])
       OR p_valor->>'sin_responsable' IS DISTINCT FROM 'se puede desarrollar y probar, pero no publicar' THEN
      RAISE EXCEPTION 'La revisión técnica humana no se puede relajar desde la configuración' USING ERRCODE = 'check_violation';
    END IF;
  WHEN 'fuentes.autorizadas' THEN
    FOR x IN SELECT jsonb_array_elements_text(COALESCE(p_valor->'dominios', '[]')) LOOP
      IF NOT EXISTS (SELECT 1 FROM ecai.fuente_dominios WHERE dominio = x AND estado = 'aprobado') THEN
        RAISE EXCEPTION 'Dominio no aprobado como fuente: % (se aprueba aparte, con su licencia)', x USING ERRCODE = 'check_violation';
      END IF;
    END LOOP;
  WHEN 'ia.modelos_por_rol' THEN
    FOR k, v IN SELECT * FROM jsonb_each(COALESCE(p_valor->'roles', '{}')) LOOP
      IF NOT EXISTS (SELECT 1 FROM ecai.modelos_catalogo WHERE modelo = v->>'modelo' AND estado = 'permitido')
         OR R->'modelos_bloqueados' ? (v->>'modelo') THEN
        RAISE EXCEPTION 'Modelo no permitido para %: %', k, v->>'modelo' USING ERRCODE = 'check_violation';
      END IF;
    END LOOP;
    IF p_valor->'roles'->'revisor_independiente'->>'modelo' = p_valor->'roles'->'redactor'->>'modelo' THEN
      RAISE EXCEPTION 'El revisor independiente debe usar un modelo distinto del redactor' USING ERRCODE = 'check_violation';
    END IF;
  WHEN 'negocio.intensidad_comercial' THEN
    IF COALESCE((p_valor->>'por_defecto')::int, 0) NOT BETWEEN 0 AND 3 THEN RAISE EXCEPTION 'Intensidad fuera de 0 a 3' USING ERRCODE = 'check_violation'; END IF;
    IF p_valor->'niveles'->'3'->>'precios' IS DISTINCT FROM 'solo si una fuente vigente verificada los respalda' THEN
      RAISE EXCEPTION 'La intensidad 3 debe conservar la regla de precios verificados' USING ERRCODE = 'check_violation';
    END IF;
  WHEN 'editorial.creatividad', 'editorial.profundidad' THEN
    IF COALESCE((p_valor->>'por_defecto')::int, 3) NOT BETWEEN 1 AND 5 THEN RAISE EXCEPTION '% fuera de 1 a 5', p_clave USING ERRCODE = 'check_violation'; END IF;
  WHEN 'terminologia.sinonimos' THEN
    IF jsonb_typeof(p_valor->'grupos') <> 'array' OR jsonb_array_length(p_valor->'grupos') NOT BETWEEN 1 AND 500 THEN
      RAISE EXCEPTION 'El diccionario necesita una lista de grupos (1 a 500)' USING ERRCODE = 'check_violation';
    END IF;
    IF EXISTS (SELECT 1 FROM jsonb_array_elements(p_valor->'grupos') g
                WHERE COALESCE(trim(g->>'termino'), '') = '' OR COALESCE(jsonb_typeof(g->'sinonimos'), '') <> 'array'
                   OR CASE WHEN jsonb_typeof(g->'sinonimos') = 'array' THEN jsonb_array_length(g->'sinonimos') = 0 ELSE true END
                   OR length(g::text) > 2000) THEN
      RAISE EXCEPTION 'Cada grupo del diccionario necesita un término y al menos un sinónimo' USING ERRCODE = 'check_violation';
    END IF;
  ELSE NULL;
  END CASE;
END $$;

CREATE OR REPLACE FUNCTION ecai.encargo_contexto(p jsonb, p_incluir_propuestos boolean DEFAULT false) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE R jsonb := ecai.restricciones_inviolables(); cfg jsonb; usados text[] := ARRAY['editorial.secciones','editorial.publicos','editorial.niveles_tecnicos',
  'editorial.extension_email','editorial.extension_articulo','editorial.creatividad','editorial.profundidad','editorial.recursos_visuales','editorial.estructura',
  'negocio.intensidad_comercial','negocio.llamados_accion','estrategia.objetivos','estrategia.prioridades_tematicas','revision.dimensiones','fuentes.autorizadas',
  'correccion.limites','publicacion.revision_tecnica','terminologia.sinonimos'];
  sec jsonb; pub jsonb; niv jsonb; obj jsonb; cre int; pro int; ins int; ins_max int; avisos jsonb := '[]'; lim jsonb; riesgo boolean;
  fecha date := COALESCE(NULLIF(p->>'fecha', '')::date, CURRENT_DATE); sub jsonb; ll jsonb; fuentes jsonb;
BEGIN
  cfg := ecai.parametros_vigentes(fecha, p->>'campana', p_incluir_propuestos);
  sec := cfg->'editorial.secciones'->'valor'->'secciones'->(p->>'seccion');
  pub := cfg->'editorial.publicos'->'valor'->'publicos'->(p->>'publico');
  niv := cfg->'editorial.niveles_tecnicos'->'valor'->'niveles'->(p->>'nivel');
  obj := cfg->'estrategia.objetivos'->'valor'->'objetivos'->(p->>'objetivo');
  IF sec IS NULL OR pub IS NULL OR niv IS NULL OR obj IS NULL THEN
    RAISE EXCEPTION 'Encargo inválido (sección %, público %, nivel %, objetivo %): alguno no existe en la configuración',
      p->>'seccion', p->>'publico', p->>'nivel', p->>'objetivo' USING ERRCODE = 'check_violation';
  END IF;
  riesgo := COALESCE((p->>'tema_de_riesgo')::boolean, false);
  -- Precedencia: lo pedido en el encargo > parámetro de campaña o temporal > valor por defecto de la sección > parámetro global.
  cre := LEAST(GREATEST(COALESCE((p->>'creatividad')::int,
           CASE WHEN cfg->'editorial.creatividad'->>'alcance' IN ('campana','temporal') THEN (cfg->'editorial.creatividad'->'valor'->>'por_defecto')::int END,
           (sec->>'creatividad_por_defecto')::int, (cfg->'editorial.creatividad'->'valor'->>'por_defecto')::int, 3), 1), 5);
  IF riesgo AND cre > (R->>'creatividad_maxima_en_temas_de_riesgo')::int THEN
    avisos := avisos || to_jsonb('Creatividad ' || cre || ' bajada a ' || (R->>'creatividad_maxima_en_temas_de_riesgo') || ' por ser un tema de riesgo');
    cre := (R->>'creatividad_maxima_en_temas_de_riesgo')::int;
  END IF;
  -- Profundidad: encargo > campaña o temporal > valor por defecto del público (p. ej. consumidores 2) > global.
  pro := LEAST(GREATEST(COALESCE((p->>'profundidad')::int,
           CASE WHEN cfg->'editorial.profundidad'->>'alcance' IN ('campana','temporal') THEN (cfg->'editorial.profundidad'->'valor'->>'por_defecto')::int END,
           (pub->>'profundidad_por_defecto')::int, (cfg->'editorial.profundidad'->'valor'->>'por_defecto')::int, 3), 1), 5);
  IF pro >= 5 AND p->>'nivel' IN ('basico', 'intermedio') THEN
    avisos := avisos || to_jsonb('Profundidad 5 con nivel ' || (p->>'nivel') || ': combinación poco habitual');
  END IF;
  IF NOT COALESCE(pub->'niveles_habituales', '[]') ? (p->>'nivel') THEN
    avisos := avisos || to_jsonb('Nivel ' || (p->>'nivel') || ' poco habitual para ' || (pub->>'nombre') || ' (se respeta igual)');
  END IF;
  ins := COALESCE((p->>'intensidad_comercial')::int,
           CASE WHEN cfg->'negocio.intensidad_comercial'->>'alcance' IN ('campana','temporal') THEN (cfg->'negocio.intensidad_comercial'->'valor'->>'por_defecto')::int END,
           (sec->>'intensidad_por_defecto')::int, (cfg->'negocio.intensidad_comercial'->'valor'->>'por_defecto')::int, 0);
  ins_max := LEAST(COALESCE((sec->>'intensidad_maxima')::int, 3), (R->>'intensidad_maxima_sin_precios_verificados')::int);
  IF p->>'objetivo' <> 'conversion' AND p->>'seccion' <> 'beneficios_electro' THEN ins_max := LEAST(ins_max, 2); END IF;
  IF ins > ins_max THEN
    avisos := avisos || to_jsonb('Intensidad comercial ' || ins || ' bajada a ' || ins_max || ' (máximo de la sección o techo sin precios verificados)');
    ins := ins_max;
  END IF;
  ins := GREATEST(ins, 0);
  -- Límites de corrección: nunca por encima de los techos inviolables.
  lim := COALESCE(cfg->'correccion.limites'->'valor', '{}');
  lim := lim || jsonb_build_object(
    'max_rondas_correccion', LEAST(COALESCE((lim->>'max_rondas_correccion')::numeric, 2), (R->'techos'->>'max_rondas_correccion')::numeric),
    'max_usd_por_contenido', LEAST(COALESCE((lim->>'max_usd_por_contenido')::numeric, 0.4), (R->'techos'->>'max_usd_por_contenido')::numeric));
  -- Fuentes: intersección del parámetro con los dominios aprobados hoy.
  SELECT COALESCE(jsonb_agg(d.dominio ORDER BY d.dominio), '[]') INTO fuentes FROM ecai.fuente_dominios d
   WHERE d.estado = 'aprobado' AND (cfg->'fuentes.autorizadas' IS NULL OR cfg->'fuentes.autorizadas'->'valor'->'dominios' ? d.dominio);
  -- Llamados permitidos por la intensidad y sugeridos por el objetivo.
  SELECT COALESCE(jsonb_object_agg(k, v), '{}') INTO ll FROM jsonb_each(COALESCE(cfg->'negocio.llamados_accion'->'valor'->'tipos', '{}')) t(k, v)
   WHERE COALESCE((v->>'intensidad_minima')::int, 0) <= ins;
  SELECT COALESCE(jsonb_object_agg(k, cfg->k), '{}') INTO sub FROM unnest(usados) k WHERE cfg ? k;
  RETURN jsonb_build_object(
    'encargo', jsonb_build_object('seccion', p->>'seccion', 'publico', p->>'publico', 'nivel', p->>'nivel', 'objetivo', p->>'objetivo',
       'creatividad', cre, 'profundidad', pro, 'intensidad_comercial', ins, 'tema_de_riesgo', riesgo, 'campana', p->>'campana', 'fecha', fecha),
    'seccion', sec || jsonb_build_object('codigo', p->>'seccion'),
    'publico', pub || jsonb_build_object('codigo', p->>'publico'),
    'nivel_tecnico', niv || jsonb_build_object('codigo', p->>'nivel'),
    'objetivo', obj || jsonb_build_object('codigo', p->>'objetivo'),
    'criterios', jsonb_build_object(
       'creatividad', cfg->'editorial.creatividad'->'valor'->'niveles'->(cre::text) || jsonb_build_object('nivel', cre, 'regla', cfg->'editorial.creatividad'->'valor'->>'regla'),
       'profundidad', cfg->'editorial.profundidad'->'valor'->'niveles'->(pro::text) || jsonb_build_object('nivel', pro),
       'intensidad_comercial', cfg->'negocio.intensidad_comercial'->'valor'->'niveles'->(ins::text) || jsonb_build_object('nivel', ins)),
    'extension', jsonb_build_object('email', cfg->'editorial.extension_email'->'valor'->(pub->>'extension_de'), 'articulo', cfg->'editorial.extension_articulo'->'valor'),
    'estructura', cfg->'editorial.estructura'->'valor',
    'recursos_visuales', cfg->'editorial.recursos_visuales'->'valor',
    'llamados_accion', jsonb_build_object('permitidos', ll, 'sugeridos', cfg->'negocio.llamados_accion'->'valor'->'por_objetivo'->(p->>'objetivo'),
       'recorrido_sugerido', cfg->'negocio.llamados_accion'->'valor'->>'recorrido_sugerido'),
    'prioridades_tematicas', cfg->'estrategia.prioridades_tematicas'->'valor',
    'revision', cfg->'revision.dimensiones'->'valor',
    'correccion', lim,
    'fuentes_autorizadas', fuentes,
    'revision_tecnica_humana', cfg->'publicacion.revision_tecnica'->'valor',
    'restricciones_inviolables', R->'reglas',
    'avisos', avisos,
    'usa_propuestos', EXISTS (SELECT 1 FROM jsonb_each(sub) e WHERE e.value->>'estado' = 'propuesto'),
    'parametros_usados', (SELECT jsonb_object_agg(k, (sub->k->>'version') || CASE WHEN sub->k->>'estado' = 'propuesto' THEN ' propuesto' ELSE '' END) FROM jsonb_object_keys(sub) k),
    'huella', ecai.parametros_huella(sub));
END $$;

-- Expansión de consultas con el diccionario (propuesto incluido en modo prueba).
CREATE OR REPLACE FUNCTION ecai.consulta_expandir_diccionario(p_consulta text) RETURNS text LANGUAGE sql STABLE AS $$
  SELECT ecai.consulta_expandir(p_consulta) || COALESCE(' ' || string_agg(t, ' '), '')
  FROM (
    SELECT DISTINCT t FROM jsonb_array_elements(COALESCE(ecai.parametros_vigentes(CURRENT_DATE, NULL, ecai.modo_prueba())->'terminologia.sinonimos'->'valor'->'grupos', '[]')) g,
         LATERAL (SELECT g->>'termino' UNION ALL SELECT jsonb_array_elements_text(g->'sinonimos')) x(t)
    WHERE EXISTS (SELECT 1 FROM (SELECT g->>'termino' UNION ALL SELECT jsonb_array_elements_text(g->'sinonimos')) y(s)
                  WHERE length(s) >= 3 AND lower(p_consulta) LIKE '%' || lower(s) || '%')
  ) z;
$$;

CREATE OR REPLACE FUNCTION ecai.productos_buscar(p_consulta text, p_limite integer DEFAULT 8) RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
DECLARE q text; r jsonb;
BEGIN
  IF to_regclass('public.productos') IS NULL OR COALESCE(trim(p_consulta), '') = '' THEN
    RETURN jsonb_build_object('productos', '[]'::jsonb, 'aviso', 'sin copia de productos o sin consulta');
  END IF;
  SELECT string_agg(DISTINCT lexeme, ' | ') INTO q FROM unnest(to_tsvector('spanish', ecai.consulta_expandir_diccionario(p_consulta)));
  IF q IS NULL THEN RETURN jsonb_build_object('productos', '[]'::jsonb, 'aviso', 'consulta sin palabras útiles'); END IF;
  EXECUTE $q$
    SELECT COALESCE(jsonb_agg(x ORDER BY rk DESC), '[]') FROM (
      SELECT jsonb_build_object('codigo_articulo', codigo_articulo, 'nombre', nombre_producto, 'marca', marca, 'modelo', modelo,
                                'rubro', rubro, 'linea', linea) AS x,
             ts_rank(to_tsvector('spanish', concat_ws(' ', rubro, linea, nombre_producto, marca, modelo)), to_tsquery('spanish', $1)) AS rk
      FROM public.productos
      WHERE to_tsvector('spanish', concat_ws(' ', rubro, linea, nombre_producto, marca, modelo)) @@ to_tsquery('spanish', $1)
      ORDER BY rk DESC LIMIT $2) s $q$ INTO r USING q, LEAST(GREATEST(COALESCE(p_limite, 8), 1), 20);
  RETURN jsonb_build_object('productos', r, 'fuente', 'copia de productos en Neon (solo lectura, sin precios ni stock)',
    'aviso', 'no presentar precios, stock ni disponibilidad; el enlace al producto lo confirma una persona',
    'consulta_ampliada', ecai.consulta_expandir_diccionario(p_consulta));
END $$;

-- Propuestas (Gustavo las aprueba desde la interfaz; nada queda vigente desde acá).
DO $$
DECLARE v jsonb; ver int;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ecai.parametros_estrategia WHERE clave = 'terminologia.sinonimos') THEN
    PERFORM ecai.parametro_proponer('terminologia.sinonimos', $j${"descripcion": "Términos técnicos, comerciales y regionales usados en Argentina. Sirve para buscar (productos y fuentes) y para que los agentes escriban como se habla acá. Se amplía con nuevas versiones.",
 "regla_de_escritura": "En los textos usar el término preferido argentino; los términos de otros países solo para entender fuentes extranjeras.",
 "grupos": [
  {"termino": "interruptor diferencial", "preferido": "disyuntor diferencial", "sinonimos": ["disyuntor", "diferencial", "interruptor diferencial", "protector diferencial", "RCD", "ID"], "tipo": "regional", "nota": "En Argentina «disyuntor» se usa casi siempre para el diferencial."},
  {"termino": "interruptor termomagnético", "preferido": "termomagnética", "sinonimos": ["térmica", "termomagnética", "llave térmica", "interruptor automático", "magnetotérmico", "breaker", "PIA"], "tipo": "regional", "nota": "Magnetotérmico y PIA son términos de España."},
  {"termino": "tomacorriente", "preferido": "tomacorriente", "sinonimos": ["toma", "tomacorrientes", "enchufe hembra", "enchufe"], "tipo": "coloquial", "nota": "«Enchufe» es ambiguo: se usa para el tomacorriente y para la ficha."},
  {"termino": "ficha", "preferido": "ficha", "sinonimos": ["enchufe macho", "clavija", "enchufe"], "tipo": "coloquial", "nota": "Clavija es de España."},
  {"termino": "zapatilla", "preferido": "zapatilla", "sinonimos": ["zapatilla eléctrica", "regleta", "multitoma", "base múltiple"], "tipo": "regional", "nota": "Regleta es de España."},
  {"termino": "prolongador", "preferido": "prolongador", "sinonimos": ["alargue", "alargador", "extensión", "cable prolongador"], "tipo": "coloquial"},
  {"termino": "adaptador triple", "preferido": "triple", "sinonimos": ["triple", "adaptador múltiple", "ladrón"], "tipo": "coloquial", "nota": "Ladrón es de España."},
  {"termino": "interruptor de efecto", "preferido": "llave de luz", "sinonimos": ["llave", "llave de luz", "tecla", "interruptor", "punto"], "tipo": "coloquial"},
  {"termino": "tablero eléctrico", "preferido": "tablero", "sinonimos": ["tablero", "tablero seccional", "tablero principal", "caja de térmicas", "cuadro eléctrico"], "tipo": "regional", "nota": "Cuadro eléctrico es de España."},
  {"termino": "pilar de medición", "preferido": "pilar", "sinonimos": ["pilar de luz", "pilar", "pilastra"], "tipo": "regional"},
  {"termino": "medidor de energía", "preferido": "medidor", "sinonimos": ["medidor", "medidor de luz", "contador"], "tipo": "regional", "nota": "Contador es de España."},
  {"termino": "puesta a tierra", "preferido": "puesta a tierra", "sinonimos": ["tierra", "PAT", "conexión a tierra"], "tipo": "tecnico"},
  {"termino": "jabalina", "preferido": "jabalina", "sinonimos": ["electrodo de puesta a tierra", "pica", "barra de tierra"], "tipo": "regional", "nota": "Pica es de España."},
  {"termino": "conductor", "preferido": "cable", "sinonimos": ["cable", "cable unipolar", "conductor unipolar", "hilo"], "tipo": "tecnico"},
  {"termino": "cable tipo taller", "preferido": "cable taller", "sinonimos": ["taller", "TPR", "cable bajo goma", "cordón flexible", "cable de doble aislación"], "tipo": "comercial"},
  {"termino": "caño corrugado", "preferido": "corrugado", "sinonimos": ["corrugado", "manguera corrugada", "caño flexible", "tubo corrugado"], "tipo": "comercial"},
  {"termino": "cablecanal", "preferido": "cablecanal", "sinonimos": ["cable canal", "canaleta", "zócalo cablecanal", "moldura"], "tipo": "comercial"},
  {"termino": "lámpara", "preferido": "lámpara", "sinonimos": ["lamparita", "foco", "bombita", "bombilla", "bombillo"], "tipo": "regional", "nota": "Bombilla es de España; bombillo, de otros países."},
  {"termino": "tira LED", "preferido": "tira LED", "sinonimos": ["cinta LED", "manguera LED", "luz LED en tira"], "tipo": "comercial"},
  {"termino": "luminaria", "preferido": "artefacto de iluminación", "sinonimos": ["artefacto", "plafón", "aplique", "colgante", "farol"], "tipo": "comercial"},
  {"termino": "descargador de sobretensiones", "preferido": "protector de sobretensión", "sinonimos": ["descargador", "DPS", "SPD", "protector contra rayos", "protector de sobretensión"], "tipo": "tecnico"},
  {"termino": "protector de tensión", "preferido": "protector de tensión", "sinonimos": ["protector para heladera", "protector de electrodomésticos", "corte por baja y alta tensión"], "tipo": "comercial", "nota": "No es lo mismo que un estabilizador."},
  {"termino": "estabilizador de tensión", "preferido": "estabilizador", "sinonimos": ["estabilizador", "regulador de tensión", "AVR"], "tipo": "comercial", "nota": "No confundir con protector de tensión ni con UPS."},
  {"termino": "UPS", "preferido": "UPS", "sinonimos": ["SAI", "fuente ininterrumpida", "no break"], "tipo": "regional", "nota": "SAI es de España."},
  {"termino": "guardamotor", "preferido": "guardamotor", "sinonimos": ["protector de motor", "disyuntor de motor", "interruptor de motor"], "tipo": "tecnico"},
  {"termino": "multímetro", "preferido": "tester", "sinonimos": ["tester", "téster", "polímetro", "multímetro digital"], "tipo": "regional", "nota": "Polímetro es de España."},
  {"termino": "pinza amperométrica", "preferido": "pinza amperométrica", "sinonimos": ["pinza", "pinza amperimétrica", "pinza voltamperométrica"], "tipo": "tecnico"},
  {"termino": "detector de tensión", "preferido": "buscapolo", "sinonimos": ["buscapolo", "lápiz detector", "probador de tensión", "destornillador buscapolo"], "tipo": "coloquial"},
  {"termino": "cinta aisladora", "preferido": "cinta aisladora", "sinonimos": ["cinta", "cinta de aislar", "cinta aislante"], "tipo": "regional"},
  {"termino": "precinto", "preferido": "precinto", "sinonimos": ["precintos", "sujetacables", "abrazadera plástica", "brida"], "tipo": "regional", "nota": "Brida es de España."},
  {"termino": "fase", "preferido": "fase", "sinonimos": ["vivo", "línea", "polo vivo"], "tipo": "tecnico"},
  {"termino": "corte de energía", "preferido": "corte de luz", "sinonimos": ["corte de luz", "apagón", "se cortó la luz", "saltó la térmica"], "tipo": "coloquial"}
 ]}$j$::jsonb, 'claude',
      'Diccionario inicial de sinónimos argentinos (pedido de Gustavo): diferencial/disyuntor, termomagnética/térmica, tomacorriente/enchufe y otros');
  END IF;
  SELECT valor, version INTO v, ver FROM ecai.parametros_estrategia WHERE clave = 'editorial.publicos' ORDER BY version DESC LIMIT 1;
  IF v IS NOT NULL AND v->'publicos'->'consumidor_final' IS NOT NULL AND v->'publicos'->'consumidor_final'->>'profundidad_por_defecto' IS NULL THEN
    PERFORM ecai.parametro_proponer('editorial.publicos',
      jsonb_set(v, '{publicos,consumidor_final,profundidad_por_defecto}', '2'), 'claude',
      'Igual que la versión anterior, más profundidad 2/5 por defecto para consumidores finales (propuesta de Gustavo; el encargo puede pedir más)');
    UPDATE ecai.parametros_estrategia SET estado = 'rechazado', motivo = COALESCE(motivo, '') || ' · reemplazada por la versión ' || (ver + 1)
     WHERE clave = 'editorial.publicos' AND version = ver AND estado = 'propuesto';
  END IF;
END $$;

-- Prompts: evaluación explícita de productos con intensidad 2 o 3.
DO $pr$
DECLARE regla text := ' Productos: si la intensidad comercial es 2 o 3 y recibiste productos, evaluá cada uno y completá evaluacion_productos con la decisión (incluir o excluir) y el motivo. Incluí solo los que ayudan de verdad al lector con el tema del contenido y respetan el máximo de la intensidad; excluí los que no se relacionan o que forzarían una venta. Nunca fuerces una vinculación irrelevante. Con intensidad 0 o 1 dejá evaluacion_productos vacío.';
  campo text := ',' || chr(10) || ' "evaluacion_productos": [{"codigo_articulo": 0, "nombre": "...", "decision": "incluir | excluir", "motivo": "por qué ayuda o por qué no corresponde"}]';
  p record;
BEGIN
  FOR p IN SELECT clave, rol_modelo, sistema, plantilla, variables FROM ecai.prompts WHERE estado = 'activo' AND clave IN ('redactor.contenido', 'redactor.correccion') LOOP
    CONTINUE WHEN p.sistema LIKE '%evaluacion_productos%';
    PERFORM ecai.prompt_publicar(p.clave, p.rol_modelo, replace(p.sistema, ' Respondé solo con JSON.', regla || ' Respondé solo con JSON.'),
      regexp_replace(p.plantilla, '"requiere_revision_tecnica": true', campo || ',' || chr(10) || ' "requiere_revision_tecnica": true'), p.variables,
      'Evaluación explícita de productos con intensidad 2 o 3 (pedido de Gustavo, 2026-12-30)');
  END LOOP;
END $pr$;
