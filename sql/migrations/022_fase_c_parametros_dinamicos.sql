-- Electro Content AI · Migración 022 · Fase C: parámetros dinámicos usados por los agentes (2026-12-30)
-- Aprobado por Gustavo el 2026-12-30 10:34 ART (plan de las fases C y D, docs/etapa-3/plan-fases-c-d.md):
--  * los 17 parámetros, el versionado y la jerarquía permanente < temporal < campaña;
--  * criterios concretos por nivel de creatividad, profundidad e intensidad comercial;
--  * las configuraciones editoriales NO pueden anular seguridad, presupuesto, fuentes autorizadas ni revisión técnica;
--  * sección, público, nivel técnico y objetivo son independientes;
--  * si una observación no se resuelve por falta de evidencia: cortar el ciclo y derivar a revisión humana;
--  * lectura (solo lectura) de la copia de productos en Neon (public.productos), sin precios ni stock;
--  * Academia Electro Misiones como contexto y destino de llamados a la acción, sin consultas automáticas;
--  * registrar consumo de ejecuciones de n8n e impacto estimado sobre Neon.
-- Los valores nuevos quedan PROPUESTOS (los workflows de prueba los usan con p_incluir_propuestos); Gustavo los aprueba.
-- Sin llaves dobles en el texto (ADR-004).
BEGIN;

-- 1. Restricciones inviolables ---------------------------------------------------------------------------------------
-- Viven en una función del dueño del schema: ecai_app no puede cambiarlas y ningún parámetro las pisa.
CREATE OR REPLACE FUNCTION ecai.restricciones_inviolables() RETURNS jsonb LANGUAGE sql IMMUTABLE AS $$
  SELECT '{
    "reglas": [
      "No consultar PrestaShop ni el ecommerce, ni directa ni indirectamente, y no generar carga sobre la tienda.",
      "No enviar ni publicar contenidos. Mailchimp solo en lectura y sin modificar contactos.",
      "No inventar datos, normas, valores técnicos, pruebas, mediciones, casos ni testimonios.",
      "De AEA usar solo fichas y resúmenes públicos autorizados; nunca el texto de reglamentaciones pagas.",
      "Seguridad eléctrica, normativa y dimensionamiento requieren revisión técnica humana antes de publicar.",
      "No presentar precios, stock ni disponibilidad como vigentes si no se puede verificar su vigencia (hoy: nunca).",
      "Usar solo fuentes de dominios aprobados.",
      "Los recursos visuales son propuestas pendientes de producción; no usar imágenes del ecommerce."
    ],
    "techos": {"max_rondas_correccion": 3, "max_usd_por_contenido": 1.00, "presupuesto_etapa3_usd": 5, "corte_mensual_usd": 18},
    "modelos_bloqueados": ["gpt-6.3-astra"],
    "creatividad_maxima_en_temas_de_riesgo": 3,
    "intensidad_maxima_sin_precios_verificados": 2
  }'::jsonb;
$$;

-- 2. Catálogo de parámetros (qué claves existen, quién las usa y cómo se validan) -------------------------------------
CREATE TABLE IF NOT EXISTS ecai.parametros_catalogo (
  clave        text PRIMARY KEY,
  nombre       text NOT NULL,
  grupo        text NOT NULL CHECK (grupo IN ('editorial','negocio','estrategia','revision','fuentes','ia','limites','publicacion')),
  clase        text NOT NULL DEFAULT 'estrategico' CHECK (clase IN ('estrategico','operativo')),
  usado_por    text[] NOT NULL DEFAULT '{}',
  pedido_17    boolean NOT NULL DEFAULT false,
  descripcion  text NOT NULL
);
INSERT INTO ecai.parametros_catalogo (clave, nombre, grupo, clase, usado_por, pedido_17, descripcion) VALUES
 ('editorial.secciones','Identidad y tono de cada sección','editorial','estrategico','{redactor,revisor_editorial}',true,'Las 9 secciones: propósito, identidad, tono, formatos recomendados e intensidad comercial por defecto y máxima.'),
 ('editorial.publicos','Públicos objetivo','editorial','estrategico','{investigador,redactor,revisor_tecnico,revisor_editorial}',true,'Necesidades y lenguaje de cada público. Independiente de la sección.'),
 ('editorial.niveles_tecnicos','Nivel técnico','editorial','estrategico','{redactor,revisor_tecnico,revisor_editorial}',true,'Qué supone y qué explica cada nivel.'),
 ('editorial.extension_email','Extensión del email','editorial','estrategico','{redactor,control_extension}',true,'Rango de palabras del email por grupo de público (hipótesis).'),
 ('editorial.extension_articulo','Extensión del artículo','editorial','estrategico','{redactor,control_extension}',true,'Rango de palabras del artículo ampliado (hipótesis).'),
 ('editorial.creatividad','Creatividad','editorial','estrategico','{redactor,revisor_editorial}',true,'Escala 1 a 5 con criterios concretos por nivel.'),
 ('editorial.profundidad','Profundidad','editorial','estrategico','{investigador,redactor,revisor_editorial}',true,'Escala 1 a 5 con criterios concretos por nivel.'),
 ('editorial.recursos_visuales','Recursos visuales','editorial','estrategico','{redactor,revisor_editorial}',true,'Tipos, cantidades y reglas de los recursos visuales propuestos.'),
 ('editorial.estructura','Estructura editorial','editorial','estrategico','{redactor,revisor_editorial}',false,'Apertura con situación, email distinto del artículo.'),
 ('editorial.enfoque_publico','Enfoque por público (v1)','editorial','estrategico','{redactor}',false,'Reemplazado en la práctica por editorial.publicos; se conserva por historial.'),
 ('negocio.intensidad_comercial','Intensidad comercial','negocio','estrategico','{redactor,revisor_editorial}',true,'Escala 0 a 3 con criterios concretos por nivel.'),
 ('negocio.llamados_accion','Tipos de llamado a la acción','negocio','estrategico','{redactor}',true,'Tipos de llamado a la acción, destinos (incluida la Academia) y cuáles exige cada intensidad.'),
 ('estrategia.mezcla','Distribución educación / comunidad / comercial','estrategia','estrategico','{planificador}',true,'Mezcla objetivo de contenidos (hipótesis).'),
 ('estrategia.prioridades_tematicas','Prioridades temáticas','estrategia','estrategico','{investigador,planificador}',true,'Temas a priorizar.'),
 ('estrategia.frecuencia','Frecuencia de comunicación','estrategia','estrategico','{planificador}',true,'Límites de envíos por contacto.'),
 ('estrategia.objetivos','Objetivos de marketing','estrategia','estrategico','{investigador,redactor,revisor_editorial,planificador}',true,'Objetivos posibles, incluido inscripciones a capacitaciones.'),
 ('revision.dimensiones','Criterios y ponderaciones de evaluación','revision','estrategico','{revisor_tecnico,revisor_editorial,control_correccion}',true,'Dimensiones de la revisión editorial y sus pesos.'),
 ('fuentes.autorizadas','Fuentes de investigación autorizadas','fuentes','estrategico','{investigador,carga_fuentes}',true,'Subconjunto de los dominios aprobados que pueden usar los agentes.'),
 ('ia.modelos_por_rol','Modelos de IA por rol','ia','estrategico','{wf00_openai}',true,'Modelo de cada rol, entre los permitidos.'),
 ('correccion.limites','Límites de costos e iteraciones','limites','operativo','{control_correccion}',true,'Rondas, costo por contenido y umbral editorial, siempre bajo los techos inviolables.'),
 ('publicacion.revision_tecnica','Revisión técnica humana','publicacion','estrategico','{contenido_decidir}',false,'Temas que exigen revisión técnica humana. No se puede relajar.')
ON CONFLICT (clave) DO UPDATE SET nombre = EXCLUDED.nombre, grupo = EXCLUDED.grupo, clase = EXCLUDED.clase, usado_por = EXCLUDED.usado_por,
  pedido_17 = EXCLUDED.pedido_17, descripcion = EXCLUDED.descripcion;
-- editorial.secciones_identidad queda solo como historial (rechazado).
INSERT INTO ecai.parametros_catalogo (clave, nombre, grupo, usado_por, descripcion) VALUES
 ('editorial.secciones_identidad','Identidad de secciones (prototipo, rechazado)','editorial','{}','Ataba cada sección a un público; reemplazado por editorial.secciones.')
ON CONFLICT (clave) DO NOTHING;

-- 3. Validación: ningún parámetro puede romper las restricciones -------------------------------------------------------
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
  ELSE NULL;
  END CASE;
END $$;

-- parametro_proponer valida antes de crear la versión (la IA tampoco puede proponer algo inválido).
CREATE OR REPLACE FUNCTION ecai.parametro_proponer(p_clave text, p_valor jsonb, p_por text, p_motivo text DEFAULT NULL,
  p_clase text DEFAULT 'estrategico', p_alcance text DEFAULT 'global', p_desde date DEFAULT NULL, p_hasta date DEFAULT NULL,
  p_campana text DEFAULT NULL) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE v int;
BEGIN
  PERFORM ecai.parametro_validar(p_clave, p_valor);
  SELECT COALESCE(max(version), 0) + 1 INTO v FROM ecai.parametros_estrategia WHERE clave = p_clave;
  INSERT INTO ecai.parametros_estrategia (clave, version, valor, clase, alcance, vigente_desde, vigente_hasta, campana, motivo, propuesto_por)
  VALUES (p_clave, v, p_valor, p_clase, p_alcance, p_desde, p_hasta, p_campana, p_motivo, p_por);
  RETURN v;
END $$;

-- Rechazo y reversión (la reversión crea una versión nueva con el valor viejo: queda registrada).
CREATE OR REPLACE FUNCTION ecai.parametro_rechazar(p_clave text, p_version integer, p_persona text, p_motivo text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE ecai.parametros_estrategia SET estado = 'rechazado', motivo = COALESCE(motivo, '') || ' · rechazado por ' || p_persona || COALESCE(': ' || p_motivo, '')
   WHERE clave = p_clave AND version = p_version AND estado = 'propuesto';
  IF NOT FOUND THEN RAISE EXCEPTION 'No hay propuesta % v%', p_clave, p_version; END IF;
  RETURN jsonb_build_object('clave', p_clave, 'version', p_version, 'estado', 'rechazado');
END $$;

CREATE OR REPLACE FUNCTION ecai.parametro_revertir(p_clave text, p_a_version integer, p_por text) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE r ecai.parametros_estrategia%ROWTYPE;
BEGIN
  SELECT * INTO r FROM ecai.parametros_estrategia WHERE clave = p_clave AND version = p_a_version;
  IF NOT FOUND THEN RAISE EXCEPTION 'Versión inexistente % v%', p_clave, p_a_version; END IF;
  RETURN ecai.parametro_proponer(p_clave, r.valor, p_por, 'Reversión a la versión ' || p_a_version, r.clase, r.alcance,
                                 r.vigente_desde, r.vigente_hasta, r.campana);
END $$;

-- Al aprobar ia.modelos_por_rol se aplica a ecai.modelos (la tabla que usa WF00).
CREATE OR REPLACE FUNCTION ecai.parametro_aprobar(p_clave text, p_version integer, p_persona text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE r ecai.parametros_estrategia%ROWTYPE; k text; v jsonb;
BEGIN
  SELECT * INTO r FROM ecai.parametros_estrategia WHERE clave = p_clave AND version = p_version;
  IF NOT FOUND THEN RAISE EXCEPTION 'Parámetro inexistente: % v%', p_clave, p_version; END IF;
  IF r.estado <> 'propuesto' THEN RAISE EXCEPTION 'La versión % de % no está propuesta (estado %)', p_version, p_clave, r.estado; END IF;
  IF r.clase = 'estrategico' AND NOT EXISTS (SELECT 1 FROM ecai.aprobadores WHERE persona = p_persona AND rol = 'aprobador' AND activo
                                               AND 'estrategia' = ANY (alcance)) THEN
    RAISE EXCEPTION 'Solo un aprobador de estrategia puede aprobar parámetros estratégicos' USING ERRCODE = 'insufficient_privilege';
  END IF;
  PERFORM ecai.parametro_validar(r.clave, r.valor);
  UPDATE ecai.parametros_estrategia SET estado = 'reemplazado'
   WHERE clave = p_clave AND estado = 'vigente' AND alcance = r.alcance AND campana IS NOT DISTINCT FROM r.campana
     AND vigente_desde IS NOT DISTINCT FROM r.vigente_desde AND vigente_hasta IS NOT DISTINCT FROM r.vigente_hasta;
  UPDATE ecai.parametros_estrategia SET estado = 'vigente', aprobado_por = p_persona, aprobado_en = now() WHERE id = r.id;
  IF p_clave = 'ia.modelos_por_rol' AND r.alcance = 'global' THEN
    FOR k, v IN SELECT * FROM jsonb_each(r.valor->'roles') LOOP
      UPDATE ecai.modelos m SET modelo = v->>'modelo', precio_input_1m = c.precio_input_1m, precio_cached_1m = c.precio_cached_1m,
             precio_output_1m = c.precio_output_1m, actualizado_en = now(), notas = 'ia.modelos_por_rol v' || p_version
        FROM ecai.modelos_catalogo c WHERE m.rol = k AND c.modelo = v->>'modelo';
    END LOOP;
  END IF;
  RETURN jsonb_build_object('clave', p_clave, 'version', p_version, 'estado', 'vigente');
END $$;

-- En modo prueba (p_incluir_propuestos) una propuesta compite con la misma precedencia de alcance; dentro del mismo
-- alcance gana la vigente. Sin modo prueba solo cuentan las vigentes.
CREATE OR REPLACE FUNCTION ecai.parametros_vigentes(p_fecha date DEFAULT CURRENT_DATE, p_campana text DEFAULT NULL,
  p_incluir_propuestos boolean DEFAULT false) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH c AS (
    SELECT DISTINCT ON (clave) clave, version, valor, estado, alcance, clase
    FROM ecai.parametros_estrategia
    WHERE (estado = 'vigente' OR (p_incluir_propuestos AND estado = 'propuesto'))
      AND (alcance = 'global'
           OR (alcance = 'temporal' AND p_fecha BETWEEN vigente_desde AND vigente_hasta)
           OR (alcance = 'campana' AND campana = p_campana))
    ORDER BY clave, CASE alcance WHEN 'campana' THEN 1 WHEN 'temporal' THEN 2 ELSE 3 END, (estado = 'vigente') DESC, version DESC
  )
  SELECT COALESCE(jsonb_object_agg(clave, jsonb_build_object('valor', valor, 'version', version, 'estado', estado,
           'alcance', alcance, 'clase', clase)), '{}') FROM c;
$$;

-- 4. Aprobaciones de Gustavo del 2026-12-30 (10:10 ART) -------------------------------------------------------------
DO $a$
DECLARE g text := 'Gustavo (mensaje del 2026-12-30 10:10)'; v int;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.parametros_estrategia WHERE clave = 'editorial.secciones') THEN RETURN; END IF;
  IF EXISTS (SELECT 1 FROM ecai.parametros_estrategia WHERE clave = 'editorial.extension_articulo' AND version = 1 AND estado = 'propuesto') THEN
    PERFORM ecai.parametro_aprobar('editorial.extension_articulo', 1, 'Gustavo');
    UPDATE ecai.parametros_estrategia SET aprobado_por = g WHERE clave = 'editorial.extension_articulo' AND version = 1;
  END IF;
  -- correccion.limites: la v1 la había puesto el sistema; Gustavo la confirmó con los mismos valores.
  IF EXISTS (SELECT 1 FROM ecai.parametros_estrategia WHERE clave = 'correccion.limites') THEN
    v := ecai.parametro_proponer('correccion.limites', (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'correccion.limites' AND version = 1)
           || '{"corte_por_falta_de_evidencia": "detener el ciclo y derivar a revisión humana"}'::jsonb,
           'Gustavo', 'Confirmado por Gustavo: 2 rondas, US$ 0,40 por contenido, umbral 4 de 5; sin evidencia se deriva', 'operativo');
    PERFORM ecai.parametro_aprobar('correccion.limites', v, 'Gustavo');
    UPDATE ecai.parametros_estrategia SET aprobado_por = g WHERE clave = 'correccion.limites' AND version = v;
  END IF;
  IF EXISTS (SELECT 1 FROM ecai.parametros_estrategia WHERE clave = 'editorial.secciones_identidad' AND estado = 'propuesto') THEN
    PERFORM ecai.parametro_rechazar('editorial.secciones_identidad', 1, 'Gustavo', 'Sección y público deben ser independientes (2026-12-30)');
  END IF;
END $a$;

-- 5. Valores propuestos de los parámetros nuevos ------------------------------------------------------------------------
DO $p$
DECLARE c text := 'claude';
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.parametros_estrategia WHERE clave = 'editorial.secciones') THEN RETURN; END IF;

  PERFORM ecai.parametro_proponer('editorial.secciones', $j$
{"secciones": {
 "electro_aprende": {"nombre": "Electro Aprende", "bloque": "educacion", "proposito": "enseñar conceptos, uso seguro y buenas prácticas a cualquier público",
   "identidad": "la explicación clara que te hace entender por qué pasa lo que pasa", "tono": "cercano, claro y tranquilo; explica sin asustar; usa imágenes cotidianas aunque el lector sea profesional",
   "formatos_recomendados": ["explicacion_tecnica", "preguntas_frecuentes", "tutorial"], "intensidad_por_defecto": 0, "intensidad_maxima": 1, "creatividad_por_defecto": 3},
 "electro_lab": {"nombre": "Electro Lab", "bloque": "educacion", "proposito": "analizar productos, fichas y soluciones con criterio técnico, para cualquier público",
   "identidad": "el laboratorio que mira los datos con lupa y separa lo que la ficha dice de lo que se supone", "tono": "riguroso y curioso; para consumidores traduce los datos a decisiones de compra y uso; para profesionales va al detalle que cambia el resultado en obra",
   "formatos_recomendados": ["comparativa", "explicacion_tecnica", "prueba_producto"], "intensidad_por_defecto": 1, "intensidad_maxima": 2, "creatividad_por_defecto": 3,
   "advertencias": ["no inventar pruebas ni mediciones: sin datos propios reales es un análisis de fichas y documentación, y se dice así"]},
 "preguntale_al_experto": {"nombre": "Preguntale al experto", "bloque": "educacion", "proposito": "responder dudas técnicas concretas y frecuentes",
   "identidad": "la respuesta directa a la pregunta que todos se hacen", "tono": "directo y resolutivo: la pregunta como título, la respuesta en las primeras líneas y después el porqué",
   "formatos_recomendados": ["preguntas_frecuentes", "explicacion_tecnica"], "intensidad_por_defecto": 0, "intensidad_maxima": 1, "creatividad_por_defecto": 2,
   "advertencias": ["la pregunta debe ser plausible; no atribuirla a una persona real si no lo es"]},
 "transforma_tu_espacio": {"nombre": "Transformá tu espacio", "bloque": "educacion", "proposito": "ideas y proyectos para el hogar, el local o la obra",
   "identidad": "la inspiración con los pies en la tierra: qué se puede hacer y qué hay que tener en cuenta", "tono": "inspirador y práctico; visual; siempre marca cuándo hace falta un profesional",
   "formatos_recomendados": ["tutorial", "guia_compra", "caso_practico"], "intensidad_por_defecto": 1, "intensidad_maxima": 2, "creatividad_por_defecto": 4},
 "novedades_profesionales": {"nombre": "Novedades para profesionales", "bloque": "educacion", "proposito": "lanzamientos, normativa y capacitaciones relevantes para el oficio",
   "identidad": "lo que un profesional necesita saber esta semana", "tono": "informativo y concreto: qué cambió, a quién afecta y qué hacer",
   "formatos_recomendados": ["lanzamiento", "evento_capacitacion", "explicacion_tecnica"], "intensidad_por_defecto": 1, "intensidad_maxima": 2, "creatividad_por_defecto": 2,
   "advertencias": ["toda novedad normativa pasa por revisión técnica humana y fichas públicas de AEA"]},
 "historias_que_conectan": {"nombre": "Historias que conectan", "bloque": "comunidad", "proposito": "historias reales de clientes, profesionales o de la comunidad",
   "identidad": "las personas detrás de la electricidad", "tono": "narrativo, humano y respetuoso",
   "formatos_recomendados": ["historia", "entrevista", "caso_practico"], "intensidad_por_defecto": 0, "intensidad_maxima": 1, "creatividad_por_defecto": 4,
   "advertencias": ["solo historias reales con consentimiento; nunca inventar personas, testimonios ni casos"]},
 "electro_por_dentro": {"nombre": "Electro por dentro", "bloque": "comunidad", "proposito": "la empresa, su equipo y su forma de trabajar",
   "identidad": "quiénes somos y por qué hacemos lo que hacemos", "tono": "cálido, transparente y orgulloso sin exagerar",
   "formatos_recomendados": ["historia", "entrevista"], "intensidad_por_defecto": 0, "intensidad_maxima": 1, "creatividad_por_defecto": 3,
   "advertencias": ["datos de la empresa solo si los aporta Gustavo o una fuente interna aprobada; los materiales de capacitación interna no se publican"]},
 "desafio_electro": {"nombre": "Desafío Electro", "bloque": "comunidad", "proposito": "desafíos, trivias y participación de la comunidad",
   "identidad": "aprender jugando y mostrar lo que sabés", "tono": "lúdico y motivador, con la respuesta correcta siempre bien fundamentada",
   "formatos_recomendados": ["preguntas_frecuentes", "anuncio_simple"], "intensidad_por_defecto": 0, "intensidad_maxima": 1, "creatividad_por_defecto": 5,
   "advertencias": ["concursos con premios requieren bases aprobadas por Gustavo"]},
 "beneficios_electro": {"nombre": "Beneficios Electro", "bloque": "comercial", "proposito": "ofertas, financiación y beneficios comerciales",
   "identidad": "beneficios claros y honestos", "tono": "claro y concreto, sin urgencias falsas",
   "formatos_recomendados": ["producto_destacado", "catalogo_ofertas", "anuncio_simple"], "intensidad_por_defecto": 2, "intensidad_maxima": 3, "creatividad_por_defecto": 3,
   "advertencias": ["precios, promociones y stock solo con una fuente vigente verificada; hoy no hay ninguna conectada"]}
}}$j$::jsonb, c, 'Fase C: identidad de las 9 secciones, independiente del público (pedido de Gustavo 2026-12-30)');

  PERFORM ecai.parametro_proponer('editorial.publicos', $j$
{"publicos": {
 "consumidor_final": {"nombre": "Consumidor final", "perfiles_taxonomia": ["consumidor_hogar", "consumidor_proyecto"], "extension_de": "consumidor final",
   "necesidades": "entender qué pasa en su casa, usar la instalación con seguridad, elegir bien qué comprar y saber cuándo llamar a un profesional",
   "lenguaje": "situaciones cotidianas, lenguaje sencillo, frases cortas, comprensión visual; nunca indica maniobras en el tablero y siempre deriva a un electricista matriculado",
   "niveles_habituales": ["basico", "intermedio"]},
 "electricistas_instaladores": {"nombre": "Electricistas e instaladores", "perfiles_taxonomia": ["electricista", "instalador"], "extension_de": "electricistas e instaladores",
   "necesidades": "conocimiento práctico que les ahorre errores, tiempo y reclamos; criterios para elegir y verificar; novedades del oficio",
   "lenguaje": "de colega; conocimientos prácticos interesantes incluso para quien tiene años de oficio",
   "niveles_habituales": ["intermedio", "profesional", "especializado"]},
 "profesionales_obra": {"nombre": "Contratistas y proyectistas", "perfiles_taxonomia": ["contratista_obra", "profesional_sin_distinguir"], "extension_de": "electricistas e instaladores",
   "necesidades": "criterios de selección, compatibilidad, documentación técnica y planificación de obra",
   "lenguaje": "técnico y ejecutivo: decisiones, criterios y documentación", "niveles_habituales": ["profesional", "especializado"]},
 "empresas_comercios": {"nombre": "Empresas y comercios", "perfiles_taxonomia": ["empresa_institucion", "comercio_revendedor"], "extension_de": "electricistas e instaladores",
   "necesidades": "continuidad, eficiencia, mantenimiento y reposición; argumentos para sus propios clientes",
   "lenguaje": "claro y orientado a resultados", "niveles_habituales": ["intermedio", "profesional"]}
}}$j$::jsonb, c, 'Fase C: públicos independientes de la sección');

  PERFORM ecai.parametro_proponer('editorial.niveles_tecnicos', $j$
{"niveles": {
 "basico": {"nombre": "Básico", "supone": "ningún conocimiento técnico", "criterios": "sin siglas ni jerga; cada término técnico se explica con una imagen cotidiana; ningún cálculo; como mucho un dato numérico y explicado"},
 "intermedio": {"nombre": "Intermedio", "supone": "conocimientos generales (qué es un circuito, una potencia)", "criterios": "datos técnicos explicados (potencia, IP, consumo, sensibilidad); siglas aclaradas la primera vez; sin cálculos complejos"},
 "profesional": {"nombre": "Profesional", "supone": "oficio: instalación, tableros, lectura de fichas", "criterios": "especificaciones, criterios de selección y verificación, errores de campo; no explica lo básico del oficio; cita la fuente de cada dato"},
 "especializado": {"nombre": "Especializado", "supone": "formación técnica avanzada", "criterios": "cálculo, coordinación, normativa detallada (solo con fuentes autorizadas), casos límite; tablas y referencias"}
}}$j$::jsonb, c, 'Fase C: niveles técnicos de la taxonomía v2 con criterios de redacción');

  PERFORM ecai.parametro_proponer('editorial.creatividad', $j$
{"por_defecto": 3, "regla": "la creatividad cambia la forma, nunca los datos técnicos", "niveles": {
 "1": {"nombre": "Sobria", "criterios": "estructura directa; asunto descriptivo; sin metáforas, humor ni preguntas retóricas"},
 "2": {"nombre": "Clara con un toque", "criterios": "una situación o ejemplo cotidiano; asunto informativo con un dato que intriga; tono serio"},
 "3": {"nombre": "Equilibrada", "criterios": "apertura con una escena concreta; una analogía; asunto que despierta curiosidad sin exagerar; preguntas solo si ayudan"},
 "4": {"nombre": "Expresiva", "criterios": "narrativa breve con una escena o personaje genérico; giros en el asunto; ritmo variado; recursos visuales más ambiciosos"},
 "5": {"nombre": "Audaz", "criterios": "formato no convencional (mito o realidad, diálogo, desafío, lista inesperada); humor ligero si el tema lo permite; nunca en temas de riesgo, donde el tope es 3"}
}}$j$::jsonb, c, 'Fase C: criterios concretos de creatividad (pedido de Gustavo)');

  PERFORM ecai.parametro_proponer('editorial.profundidad', $j$
{"por_defecto": 3, "niveles": {
 "1": {"nombre": "Una idea", "criterios": "una sola idea; artículo con un concepto; ningún dato numérico salvo imprescindible", "fragmentos_investigacion": 6},
 "2": {"nombre": "Concepto y porqué", "criterios": "la idea y su causa; un ejemplo; uno o dos datos con fuente", "fragmentos_investigacion": 8},
 "3": {"nombre": "Práctica", "criterios": "idea, cómo se aplica y un error frecuente; dos o tres datos técnicos con fuente", "fragmentos_investigacion": 10},
 "4": {"nombre": "Detalle técnico", "criterios": "comparaciones, lectura de fichas y criterios de verificación; cuatro a seis datos con fuente; una tabla en el artículo", "fragmentos_investigacion": 14},
 "5": {"nombre": "Especialista", "criterios": "casos límite, interacción entre variables y matices de normativa (solo con fuentes autorizadas); tabla de referencia; pensada para nivel profesional o especializado", "fragmentos_investigacion": 18}
}}$j$::jsonb, c, 'Fase C: criterios concretos de profundidad (pedido de Gustavo)');

  PERFORM ecai.parametro_proponer('negocio.intensidad_comercial', $j$
{"por_defecto": 0, "regla": "la sección define el máximo; el objetivo y la campaña pueden subirla hasta ese máximo y nunca por encima del techo inviolable", "niveles": {
 "0": {"nombre": "Sin vinculación comercial", "criterios": "ningún producto ni categoría; marcas solo si vienen de una fuente citada; llamado a la acción no comercial (artículo, capacitación o consulta a un asesor)", "max_productos": 0, "precios": "nunca"},
 "1": {"nombre": "Referencia suave", "criterios": "puede mencionar un tipo de producto o una categoría como recurso, en el artículo; ningún producto con nombre en el email", "max_productos": 0, "precios": "nunca"},
 "2": {"nombre": "Vinculación útil", "criterios": "hasta 3 productos relacionados con justificación técnica, en un bloque al final del artículo; el email puede tener un llamado secundario a una categoría; sin urgencia", "max_productos": 3, "precios": "nunca"},
 "3": {"nombre": "Comercial", "criterios": "producto o categoría protagonista con beneficios; llamado principal a producto o categoría; solo en Beneficios Electro o con objetivo conversión", "max_productos": 6, "precios": "solo si una fuente vigente verificada los respalda"}
}}$j$::jsonb, c, 'Fase C: criterios concretos de intensidad comercial (pedido de Gustavo)');

  PERFORM ecai.parametro_proponer('negocio.llamados_accion', $j$
{"tipos": {
 "leer_articulo": {"nombre": "Leer el artículo ampliado", "intensidad_minima": 0, "destino": "artículo ampliado del mismo contenido"},
 "capacitacion_academia": {"nombre": "Capacitación en la Academia Electro Misiones", "intensidad_minima": 0,
   "destino": "https://academia.electromisiones.com.ar/course/index.php?categoryid=41", "nota": "cursos abiertos al público; no citar ni enlazar material de capacitación interna; no se consulta la Academia de forma automática: el curso concreto lo confirma una persona"},
 "consultar_asesor": {"nombre": "Consultar a un asesor", "intensidad_minima": 0, "destino": "canal de asesores a definir por Gustavo", "texto_sugerido": "Si tenés dudas, consultá a nuestros asesores."},
 "articulo_complementario": {"nombre": "Artículo complementario", "intensidad_minima": 0, "destino": "otro artículo de Electro Content AI"},
 "descargar_documentacion": {"nombre": "Documentación técnica descargable", "intensidad_minima": 0, "destino": "documento de una fuente aprobada, enlazado a su sitio oficial"},
 "ver_video": {"nombre": "Video explicativo", "intensidad_minima": 0, "destino": "solo si existe; si no, se propone como recurso visual pendiente"},
 "ver_categoria": {"nombre": "Ver una categoría del ecommerce", "intensidad_minima": 1, "destino": "categoría a confirmar por una persona (no se consulta la tienda)"},
 "ver_producto": {"nombre": "Ver un producto", "intensidad_minima": 2, "destino": "producto de la copia en Neon; enlace a confirmar por una persona"}},
 "por_objetivo": {"educacion": ["leer_articulo", "capacitacion_academia"], "autoridad_tecnica": ["leer_articulo", "descargar_documentacion", "capacitacion_academia"],
   "inscripcion_capacitaciones": ["capacitacion_academia"], "comunidad": ["leer_articulo", "consultar_asesor"], "confianza": ["consultar_asesor", "leer_articulo"],
   "generacion_demanda": ["consultar_asesor", "ver_categoria"], "conversion": ["ver_producto", "ver_categoria"], "retencion": ["leer_articulo", "capacitacion_academia"], "notoriedad": ["leer_articulo"]},
 "recorrido_sugerido": "correo educativo → artículo ampliado → capacitación relacionada"}$j$::jsonb, c, 'Fase C: llamados a la acción configurables, con la Academia como destino');

  PERFORM ecai.parametro_proponer('editorial.recursos_visuales', $j$
{"email": {"max": 1}, "articulo": {"min": 2, "max": 4},
 "tipos": ["ilustración", "esquema", "infografía", "tabla comparativa", "foto", "video corto"],
 "reglas": ["cada recurso dice qué muestra exactamente y qué ayuda a entender", "son propuestas pendientes de producción: nunca se presentan como imágenes existentes",
            "no usar imágenes del ecommerce", "para consumidores priorizar esquemas simples y escenas cotidianas; para profesionales, tablas y diagramas"]}$j$::jsonb,
    c, 'Fase C: reglas de recursos visuales');

  PERFORM ecai.parametro_proponer('estrategia.mezcla',
    COALESCE((SELECT valor FROM ecai.config WHERE clave = 'estrategia.mezcla_objetivo'), '{"educacion": 0.5, "comunidad": 0.2, "comercial": 0.3, "estado": "hipotesis", "tolerancia_puntos": 10}'::jsonb),
    c, 'Fase C: la mezcla 50/20/30 pasa de ecai.config a parámetros versionados (sigue siendo hipótesis)');

  PERFORM ecai.parametro_proponer('estrategia.prioridades_tematicas',
    '{"temas": [{"tema": "protecciones eléctricas en la vivienda y la obra", "prioridad": "alta", "motivo": "tema del prototipo; a confirmar por Gustavo"}], "nota": "lista inicial mínima: Gustavo define las prioridades"}',
    c, 'Fase C: prioridades temáticas (inicial)');

  PERFORM ecai.parametro_proponer('estrategia.frecuencia',
    '{"max_emails_por_contacto_por_semana": 2, "max_educativos_por_mes": 4, "estado": "hipotesis", "usado_por": "planificador (Fase E)"}',
    c, 'Fase C: frecuencia de comunicación (hipótesis)');

  PERFORM ecai.parametro_proponer('estrategia.objetivos', $j$
{"objetivos": {
 "autoridad_tecnica": {"nombre": "Autoridad técnica", "descripcion": "posicionar a Electro Misiones como referente nacional en electricidad", "kpi": "clics únicos en contenidos técnicos"},
 "educacion": {"nombre": "Educación", "descripcion": "enseñar algo útil", "kpi": "clics únicos y lectura del artículo"},
 "inscripcion_capacitaciones": {"nombre": "Inscripciones a capacitaciones", "descripcion": "llevar a cursos abiertos de la Academia Electro Misiones", "kpi": "clics a la Academia; a futuro inscripciones, participación y finalización (con permisos y consentimiento)"},
 "comunidad": {"nombre": "Comunidad", "descripcion": "generar participación y pertenencia", "kpi": "respuestas y participación"},
 "confianza": {"nombre": "Confianza", "descripcion": "mostrar quiénes somos, respaldo y servicio", "kpi": "consultas a asesores"},
 "notoriedad": {"nombre": "Notoriedad", "descripcion": "dar a conocer la marca o una línea", "kpi": "aperturas (secundario)"},
 "generacion_demanda": {"nombre": "Generación de demanda", "descripcion": "despertar interés o consultas sin venta inmediata", "kpi": "consultas y clics a categorías"},
 "conversion": {"nombre": "Conversión", "descripcion": "venta directa", "kpi": "clics a productos (los ingresos de Mailchimp no son confiables)"},
 "retencion": {"nombre": "Retención", "descripcion": "fidelizar y mantener el permiso", "kpi": "bajas (debe bajar)"}},
 "prioridad_actual": ["autoridad_tecnica", "educacion", "inscripcion_capacitaciones"]}$j$::jsonb, c, 'Fase C: objetivos, con inscripciones a capacitaciones (pedido de Gustavo)');

  PERFORM ecai.parametro_proponer('revision.dimensiones',
    (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'revision.dimensiones' AND version = 1)
    || '{"pesos": {"atencion": 0.15, "interes": 0.15, "conocimiento": 0.20, "posicionamiento_marca": 0.15, "claridad": 0.15, "adecuacion_publico": 0.10, "identidad_seccion": 0.10}, "ajuste_al_encargo": "el revisor editorial también evalúa si respeta creatividad, profundidad, nivel e intensidad comercial pedidos"}'::jsonb,
    c, 'Fase C: ponderaciones de la revisión editorial');

  PERFORM ecai.parametro_proponer('fuentes.autorizadas',
    jsonb_build_object('dominios', (SELECT jsonb_agg(dominio ORDER BY dominio) FROM ecai.fuente_dominios WHERE estado = 'aprobado'),
                       'aea', 'solo fichas y resúmenes públicos autorizados',
                       'academia', 'fuente potencial de conocimiento autorizado; sin consultas automáticas hasta que Gustavo lo apruebe'),
    c, 'Fase C: fuentes autorizadas para los agentes (subconjunto de los dominios aprobados)');

  PERFORM ecai.parametro_proponer('ia.modelos_por_rol',
    jsonb_build_object('roles', (SELECT jsonb_object_agg(rol, jsonb_build_object('modelo', modelo)) FROM ecai.modelos WHERE activo
                                  AND modelo IN (SELECT modelo FROM ecai.modelos_catalogo WHERE estado = 'permitido')),
                       'regla', 'sin sustitución automática por un modelo más costoso ante un error'),
    c, 'Fase C: modelos por rol como parámetro (valores actuales)');
END $p$;

-- 6. Productos: copia en Neon, solo lectura -----------------------------------------------------------------------------
DO $g$
BEGIN
  IF to_regclass('public.productos') IS NOT NULL THEN
    EXECUTE 'GRANT SELECT ON public.productos TO ecai_rw';
  END IF;
END $g$;

-- Búsqueda de productos relacionados. Sin precios ni stock (la copia no los tiene y no se presentan como vigentes).
CREATE OR REPLACE FUNCTION ecai.productos_buscar(p_consulta text, p_limite integer DEFAULT 8) RETURNS jsonb LANGUAGE plpgsql STABLE AS $$
DECLARE q text; r jsonb;
BEGIN
  IF to_regclass('public.productos') IS NULL OR COALESCE(trim(p_consulta), '') = '' THEN
    RETURN jsonb_build_object('productos', '[]'::jsonb, 'aviso', 'sin copia de productos o sin consulta');
  END IF;
  SELECT string_agg(DISTINCT lexeme, ' | ') INTO q FROM unnest(to_tsvector('spanish', ecai.consulta_expandir(p_consulta)));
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
    'aviso', 'no presentar precios, stock ni disponibilidad; el enlace al producto lo confirma una persona');
END $$;

-- 7. Contexto único de un encargo ---------------------------------------------------------------------------------------
-- p: {seccion, publico, nivel, objetivo, creatividad?, profundidad?, intensidad_comercial?, tema_de_riesgo?, campana?, fecha?}
CREATE OR REPLACE FUNCTION ecai.encargo_contexto(p jsonb, p_incluir_propuestos boolean DEFAULT false) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE R jsonb := ecai.restricciones_inviolables(); cfg jsonb; usados text[] := ARRAY['editorial.secciones','editorial.publicos','editorial.niveles_tecnicos',
  'editorial.extension_email','editorial.extension_articulo','editorial.creatividad','editorial.profundidad','editorial.recursos_visuales','editorial.estructura',
  'negocio.intensidad_comercial','negocio.llamados_accion','estrategia.objetivos','estrategia.prioridades_tematicas','revision.dimensiones','fuentes.autorizadas',
  'correccion.limites','publicacion.revision_tecnica'];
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
  pro := LEAST(GREATEST(COALESCE((p->>'profundidad')::int, (cfg->'editorial.profundidad'->'valor'->>'por_defecto')::int, 3), 1), 5);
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

-- 8. Contenidos: encargo, ciclo y derivación a revisión humana ---------------------------------------------------------
ALTER TABLE ecai.contenidos ADD COLUMN IF NOT EXISTS encargo jsonb;
ALTER TABLE ecai.contenidos ADD COLUMN IF NOT EXISTS lote text;
ALTER TABLE ecai.contenidos ADD COLUMN IF NOT EXISTS ciclo jsonb;
ALTER TABLE ecai.contenidos ADD COLUMN IF NOT EXISTS derivacion jsonb;
ALTER TABLE ecai.contenidos DROP CONSTRAINT IF EXISTS contenidos_estado_check;
ALTER TABLE ecai.contenidos ADD CONSTRAINT contenidos_estado_check CHECK (estado IN ('borrador','en_revision','pendiente_aprobacion','aprobado',
  'rechazado','cambios_pedidos','derivado_revision_humana'));

CREATE OR REPLACE FUNCTION ecai.contenido_derivar(p_contenido bigint, p_version integer, p_observaciones jsonb, p_motivo text) RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE ecai.contenidos SET estado = 'derivado_revision_humana', requiere_revision_tecnica = true,
         derivacion = jsonb_build_object('version', p_version, 'observaciones', COALESCE(p_observaciones, '[]'), 'motivo', p_motivo,
                                         'en', now(), 'resuelta', false)
   WHERE id = p_contenido;
  IF NOT FOUND THEN RAISE EXCEPTION 'contenido % inexistente', p_contenido; END IF;
  RETURN jsonb_build_object('contenido_id', p_contenido, 'estado', 'derivado_revision_humana');
END $$;

-- Cierra el ciclo automático de un contenido. p: {contenido_id, version_final, fin, costo_usd, historial, derivar: [observaciones]}
CREATE OR REPLACE FUNCTION ecai.contenido_ciclo_cerrar(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE cid bigint := (p->>'contenido_id')::bigint;
BEGIN
  UPDATE ecai.contenidos SET ciclo = p - 'derivar' || jsonb_build_object('cerrado_en', now()) WHERE id = cid;
  IF jsonb_array_length(COALESCE(p->'derivar', '[]')) > 0 THEN
    PERFORM ecai.contenido_derivar(cid, (p->>'version_final')::int, p->'derivar', 'observaciones que no se pueden resolver con las fuentes aprobadas');
  END IF;
  RETURN jsonb_build_object('contenido_id', cid, 'estado', (SELECT estado FROM ecai.contenidos WHERE id = cid));
END $$;

-- contenido_decidir: además de lo anterior, no se aprueba un contenido derivado sin resolver ni uno generado con
-- parámetros propuestos (sin aprobar). La aprobación técnica humana de la versión resuelve la derivación.
CREATE OR REPLACE FUNCTION ecai.contenido_decidir(p_contenido bigint, p_version integer, p_hash text, p_persona text, p_rol text,
                                                  p_decision text, p_comentario text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE h text; pv text; ultima int; c ecai.contenidos%ROWTYPE;
BEGIN
  SELECT * INTO c FROM ecai.contenidos WHERE id = p_contenido;
  IF NOT FOUND THEN RAISE EXCEPTION 'contenido % inexistente', p_contenido; END IF;
  IF p_decision NOT IN ('aprobado','rechazado','cambios') THEN RAISE EXCEPTION 'decisión inválida: %', p_decision USING ERRCODE = 'check_violation'; END IF;
  IF NOT EXISTS (SELECT 1 FROM ecai.aprobadores WHERE persona = p_persona AND rol = p_rol AND activo AND 'contenido' = ANY (alcance)) THEN
    RAISE EXCEPTION 'persona sin permiso: % como %', p_persona, p_rol USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT hash, parametros_version INTO h, pv FROM ecai.contenido_versiones WHERE contenido_id = p_contenido AND version = p_version;
  IF h IS NULL OR h <> p_hash THEN RAISE EXCEPTION 'la huella no coincide con la versión %', p_version USING ERRCODE = 'check_violation'; END IF;
  ultima := (SELECT max(version) FROM ecai.contenido_versiones WHERE contenido_id = p_contenido);
  IF p_version <> ultima THEN RAISE EXCEPTION 'solo se decide sobre la última versión (%)', ultima USING ERRCODE = 'check_violation'; END IF;
  IF p_rol = 'aprobador' AND p_decision = 'aprobado' THEN
    IF c.derivacion IS NOT NULL AND NOT COALESCE((c.derivacion->>'resuelta')::boolean, false) THEN
      RAISE EXCEPTION 'tiene observaciones derivadas a revisión humana sin resolver' USING ERRCODE = 'check_violation';
    END IF;
    IF pv ILIKE '%propuesto%' THEN
      RAISE EXCEPTION 'se generó con parámetros propuestos sin aprobar; solo sirve como prueba' USING ERRCODE = 'check_violation';
    END IF;
    IF c.requiere_revision_tecnica AND NOT EXISTS (
         SELECT 1 FROM ecai.aprobaciones WHERE objeto_tipo = 'contenido' AND objeto_id = p_contenido::text AND hash_contenido = p_hash
           AND rol = 'revisor_tecnico' AND decision = 'aprobado' AND invalidada_en IS NULL) THEN
      RAISE EXCEPTION 'requiere revisión técnica humana aprobada de esta versión' USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  INSERT INTO ecai.aprobaciones (objeto_tipo, objeto_id, hash_contenido, decision, comentario, decidido_por, version, rol)
  VALUES ('contenido', p_contenido::text, p_hash, p_decision, p_comentario, p_persona, p_version, p_rol);
  UPDATE ecai.contenidos SET
      derivacion = CASE WHEN p_rol = 'revisor_tecnico' AND p_decision = 'aprobado' AND derivacion IS NOT NULL
                        THEN derivacion || jsonb_build_object('resuelta', true, 'resuelta_por', p_persona, 'resuelta_en', now()) ELSE derivacion END,
      estado = CASE
      WHEN p_decision = 'cambios' THEN 'cambios_pedidos'
      WHEN p_decision = 'rechazado' THEN 'rechazado'
      WHEN p_rol = 'aprobador' THEN 'aprobado'
      ELSE 'pendiente_aprobacion' END
   WHERE id = p_contenido;
  RETURN jsonb_build_object('ok', true, 'estado', (SELECT estado FROM ecai.contenidos WHERE id = p_contenido));
END $$;

-- 9. Consumo de plataforma: ejecuciones de n8n e impacto estimado sobre Neon ------------------------------------------
CREATE OR REPLACE VIEW ecai.v_consumo_plataforma AS
SELECT (e.iniciada_en AT TIME ZONE 'America/Argentina/Buenos_Aires')::date AS dia, e.workflow,
       count(*) AS ejecuciones_n8n,
       count(*) FILTER (WHERE e.estado = 'error') AS con_error,
       round(sum(EXTRACT(epoch FROM (COALESCE(e.finalizada_en, e.iniciada_en) - e.iniciada_en)))::numeric, 1) AS segundos_totales,
       (SELECT round(COALESCE(sum(ci.costo_usd), 0), 4) FROM ecai.consumo_ia ci WHERE ci.ejecucion_id = ANY (array_agg(e.id))) AS costo_ia_usd
FROM ecai.ejecuciones e GROUP BY 1, 2;

CREATE OR REPLACE FUNCTION ecai.neon_impacto() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT jsonb_build_object(
    'tamano_schema_ecai_mb', round((SELECT sum(pg_total_relation_size(c.oid)) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                                    WHERE n.nspname = 'ecai' AND c.relkind IN ('r','m','i','t'))::numeric / 1048576, 2),
    'tablas_mayores', (SELECT jsonb_agg(jsonb_build_object('tabla', relname, 'mb', round(pg_total_relation_size(c.oid)::numeric / 1048576, 2)) ORDER BY pg_total_relation_size(c.oid) DESC)
                       FROM (SELECT c.oid, c.relname FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
                             WHERE n.nspname = 'ecai' AND c.relkind = 'r' ORDER BY pg_total_relation_size(c.oid) DESC LIMIT 5) c),
    'ejecuciones_ultimos_30_dias', (SELECT count(*) FROM ecai.ejecuciones WHERE iniciada_en >= now() - interval '30 days'),
    'segundos_de_ejecucion_30_dias', (SELECT round(COALESCE(sum(EXTRACT(epoch FROM (finalizada_en - iniciada_en))), 0)::numeric, 0)
                                      FROM ecai.ejecuciones WHERE iniciada_en >= now() - interval '30 days' AND finalizada_en IS NOT NULL),
    'nota', 'estimación: cada ejecución de ECAI hace pocas consultas cortas a Neon; el cómputo de Neon se aproxima por el tiempo de ejecución');
$$;

-- 10. Prompts v3: todo criterio editorial viene del contexto del encargo ----------------------------------------------
DO $pr$
DECLARE ab text := repeat(chr(123), 2); ce text := repeat(chr(125), 2);
  comun text := 'Trabajás para Electro Content AI, el sistema editorial de Electro Misiones, una empresa argentina que quiere ser referente nacional en electricidad con un ecosistema de contenidos, conocimiento, capacitación y relaciones comerciales. Escribís en español rioplatense (vos). Todos los criterios editoriales (sección, público, nivel técnico, objetivo, creatividad, profundidad, intensidad comercial, extensión, llamados a la acción y recursos visuales) vienen en el CONTEXTO DEL ENCARGO: seguilos al pie de la letra y no supongas otros. Las restricciones inviolables del contexto mandan sobre cualquier criterio editorial. Nunca inventás datos, normas, valores técnicos, pruebas, mediciones, casos, testimonios, precios ni stock: lo que no está en las fuentes no existe para vos.';
  esquema text := '{"encargo": "copiá el objeto encargo del contexto", "objetivo_editorial": "qué debe entender o hacer el lector, en una frase", "idea_central": "la única idea que el lector se tiene que llevar del email",
 "email": {"asunto": "hasta 55 caracteres", "asuntos_alternativos": ["...", "..."], "preheader": "hasta 90 caracteres",
           "cuerpo": "el email en Markdown, dentro de la extensión del contexto, que empieza con una situación, un problema o una pregunta, con la identidad y el tono de la sección",
           "llamado_a_la_accion": {"tipo": "uno de llamados_accion.permitidos", "texto": "...", "destino": "el destino del tipo"}},
 "articulo": {"titulo": "...", "bajada": "una o dos frases", "cuerpo": "artículo ampliado en Markdown, con subtítulos, dentro de la extensión del contexto",
              "llamados_secundarios": [{"tipo": "...", "texto": "...", "destino": "..."}]},
 "recursos_visuales": [{"tipo": "...", "descripcion": "qué muestra exactamente", "ubicacion": "email | articulo", "objetivo": "qué ayuda a entender", "estado": "pendiente_de_produccion"}],
 "vinculaciones": [{"tipo": "producto | categoria | documentacion | video | capacitacion | asesor | articulo", "referencia": "código de artículo de la lista de productos, nombre de categoría o destino", "justificacion": "por qué le sirve al lector", "ubicacion": "email | articulo"}],
 "oportunidad_capacitacion": {"hay": true, "tema": "posible capacitación relacionada o nueva a desarrollar", "por_que": "..."},
 "afirmaciones": [{"afirmacion": "cada dato técnico del email o del artículo", "fragmento_ids": [ids del dossier]}],
 "fuentes": [{"editor": "...", "titulo": "...", "url": "..."}],
 "observaciones_atendidas": [{"observacion": "...", "como_se_resolvio": "..."}],
 "requiere_revision_tecnica": true, "motivo_revision_tecnica": "..."}';
  reglas_vinc text := ' Vinculaciones: respetá la intensidad comercial del contexto (cantidad máxima de productos y ubicación). Los productos solo pueden salir de la lista de productos relacionados que te pasamos, por su código de artículo, y nunca con precio, stock ni disponibilidad. Con intensidad 0 la lista de vinculaciones no tiene productos ni categorías. Las capacitaciones apuntan a la Academia Electro Misiones (cursos abiertos al público); no inventes nombres de cursos: describí el tema y una persona confirma el curso. Las citas van en afirmaciones y fuentes, nunca entre corchetes dentro del texto.';
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'redactor.contenido' AND version >= 3) THEN RETURN; END IF;

  PERFORM ecai.prompt_publicar('redactor.contenido', 'redactor',
    comun || ' Sos el redactor. El email es una puerta: capta la atención, despierta interés, deja una sola idea útil y lleva al artículo ampliado, donde se desarrolla el resto.' || reglas_vinc || ' Respondé solo con JSON.',
    replace(replace('Contexto del encargo (criterios y restricciones):
[[contexto]]
Productos relacionados disponibles (copia de solo lectura; puede estar vacía):
[[productos]]
Observaciones previas a resolver:
[[observaciones_previas]]
Dossier del investigador:
[[dossier]]

Escribí el email y su artículo ampliado. Devolvé este JSON:
' || esquema, '[[', ab), ']]', ce),
    '["contexto","productos","observaciones_previas","dossier"]',
    'v3 Fase C: todos los criterios desde encargo_contexto (sección, público, nivel y objetivo independientes; creatividad, profundidad e intensidad comercial)');

  PERFORM ecai.prompt_publicar('redactor.correccion', 'redactor',
    comun || ' Sos el redactor y corregís tu contenido a partir de dos revisiones independientes, la técnica y la editorial. Resolvé los hallazgos de gravedad alta y media; los de gravedad baja, si mejoran el texto. Mantené lo que funciona. Si una sugerencia técnica y una editorial chocan, gana la exactitud técnica. No agregues datos que no estén en el dossier: si una observación exige información que no está en las fuentes, no la inventes; dejala anotada en observaciones_atendidas como pendiente de revisión humana.' || reglas_vinc || ' Respondé solo con JSON.',
    replace(replace('Contexto del encargo (criterios y restricciones):
[[contexto]]
Productos relacionados disponibles:
[[productos]]
Contenido actual:
[[contenido]]
Revisión técnica:
[[revision_tecnica]]
Revisión editorial y de marketing:
[[revision_editorial]]
Dossier del investigador:
[[dossier]]

Devolvé el contenido completo corregido con este JSON:
' || esquema, '[[', ab), ']]', ce),
    '["contexto","productos","contenido","revision_tecnica","revision_editorial","dossier"]', 'v2 Fase C: criterios desde encargo_contexto');

  PERFORM ecai.prompt_publicar('revisor.contenido', 'revisor_independiente',
    comun || ' Sos el revisor técnico independiente: no escribiste el contenido y no lo reescribís. Verificás cada afirmación contra los fragmentos citados y buscás errores técnicos, riesgos de seguridad, afirmaciones sin respaldo, consejos peligrosos, valores incorrectos, problemas de adecuación al público y al nivel técnico, y violaciones de las restricciones inviolables (precios, stock, productos que no estén en la lista, ensayos inventados). Para cada hallazgo decidís si se puede resolver con las fuentes disponibles (resoluble_con_fuentes) o si necesita información que no está en ellas (requiere_evidencia_externa): en ese caso, una persona técnica tiene que resolverlo y no se debe pedir al redactor que lo complete. Sos exigente: ante la duda, lo marcás. Respondé solo con JSON.',
    replace(replace('Contexto del encargo:
[[contexto]]
Contenido a revisar (JSON):
[[contenido]]
Fragmentos de las fuentes citadas:
[[fragmentos]]

Devolvé este JSON:
{"veredicto": "aprobable_con_revision_tecnica | requiere_cambios | rechazar", "puntaje": 0 a 10,
 "hallazgos": [{"tipo": "error_tecnico | afirmacion_sin_fuente | fuente_no_respalda | riesgo_seguridad | normativa | publico_inadecuado | nivel_inadecuado | restriccion | tono | otro",
                "gravedad": "alta | media | baja", "resolucion": "resoluble_con_fuentes | requiere_evidencia_externa",
                "texto_original": "cita exacta", "problema": "...", "sugerencia": "..."}],
 "afirmaciones_verificadas": [{"n": número de la afirmación empezando en 1, "respaldada": true o false, "nota": "..."}],
 "resumen": "3 a 5 líneas para Gustavo"}', '[[', ab), ']]', ce),
    '["contexto","contenido","fragmentos"]', 'v2 Fase C: clasifica cada hallazgo por resolubilidad con las fuentes');

  PERFORM ecai.prompt_publicar('revisor.editorial', 'revisor_independiente',
    comun || ' Sos el revisor editorial y de marketing: no escribiste el contenido y no lo reescribís. No revisás la exactitud técnica, salvo que algo sea confuso. Evaluás como el editor exigente de una marca que quiere ser referente nacional, y además si el contenido respeta lo que pidió el encargo: identidad y tono de la sección, público, nivel técnico, objetivo, creatividad, profundidad, intensidad comercial (ni más ni menos vinculación comercial que la pedida), llamados a la acción y recursos visuales. Puntuás de 1 a 5 con criterio: un 5 es excepcional. Respondé solo con JSON.',
    replace(replace('Contexto del encargo:
[[contexto]]
Medición automática de extensión: [[medicion]]
Contenido a revisar (JSON):
[[contenido]]

Devolvé este JSON:
{"veredicto": "listo_para_revision_humana | mejorable | rehacer",
 "puntajes": {"atencion": 1, "interes": 1, "conocimiento": 1, "posicionamiento_marca": 1, "claridad": 1, "adecuacion_publico": 1, "identidad_seccion": 1},
 "ajuste_al_encargo": {"creatividad": "cumple | por_debajo | por_encima", "profundidad": "cumple | por_debajo | por_encima", "intensidad_comercial": "cumple | por_debajo | por_encima", "nivel_tecnico": "cumple | por_debajo | por_encima", "comentario": "..."},
 "apertura_con_situacion": true, "email_distinto_del_articulo": true, "extension_respetada": true, "recursos_visuales_utiles": true,
 "hallazgos": [{"tipo": "atencion | interes | conocimiento | marca | claridad | publico | extension | seccion | visual | encargo | otro", "gravedad": "alta | media | baja",
                "texto_original": "cita exacta", "problema": "...", "sugerencia": "..."}],
 "fortalezas": ["..."], "resumen": "3 a 5 líneas para Gustavo"}', '[[', ab), ']]', ce),
    '["contexto","medicion","contenido"]', 'v2 Fase C: evalúa también el ajuste al encargo');
END $pr$;

GRANT SELECT ON ecai.parametros_catalogo, ecai.v_consumo_plataforma TO ecai_rw;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA ecai TO ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('022', 'Fase C: parámetros dinámicos, restricciones inviolables, encargo_contexto, derivación y productos (solo lectura)')
ON CONFLICT (version) DO NOTHING;
COMMIT;
