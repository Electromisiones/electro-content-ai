-- Electro Content AI · Migración 020 · Parámetros versionados y calidad editorial (2026-12-29)
-- Pedido de Gustavo (2026-12-29 20:25 ART), tras aprobar el funcionamiento técnico del prototipo:
--  revisión técnica separada de la editorial y de marketing; evaluar atención, interés, conocimiento y posicionamiento;
--  identidad de las secciones (Electro Aprende, Electro Lab); abrir con situaciones, problemas o preguntas; recursos
--  visuales; email distinto del artículo ampliado; extensión inicial 150-250 (consumidores) y 250-400 (profesionales)
--  como hipótesis; todo en configuración dinámica y versionada; ronda automática de corrección con límites de
--  iteraciones y costos. Revisión técnica humana obligatoria; normativa local solo con fichas públicas de AEA.
-- Diseño de parámetros según docs/arquitectura.md («Gestión dinámica de parámetros»). Sin llaves dobles (ADR-004).
BEGIN;

-- Parámetros versionados -----------------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ecai.parametros_estrategia (
  id            bigserial PRIMARY KEY,
  clave         text NOT NULL,
  version       integer NOT NULL,
  valor         jsonb NOT NULL,
  clase         text NOT NULL DEFAULT 'estrategico' CHECK (clase IN ('estrategico','operativo')),
  alcance       text NOT NULL DEFAULT 'global' CHECK (alcance IN ('global','temporal','campana')),
  vigente_desde date,
  vigente_hasta date,
  campana       text,
  estado        text NOT NULL DEFAULT 'propuesto' CHECK (estado IN ('propuesto','vigente','reemplazado','revertido','rechazado')),
  motivo        text,
  propuesto_por text NOT NULL,
  aprobado_por  text,
  aprobado_en   timestamptz,
  creado_en     timestamptz NOT NULL DEFAULT now(),
  UNIQUE (clave, version),
  CONSTRAINT parametros_temporal_chk CHECK (alcance <> 'temporal' OR (vigente_desde IS NOT NULL AND vigente_hasta IS NOT NULL)),
  CONSTRAINT parametros_campana_chk CHECK (alcance <> 'campana' OR campana IS NOT NULL),
  -- Un parámetro estratégico solo puede estar vigente si lo aprobó una persona (la IA recomienda, no decide).
  CONSTRAINT parametros_aprobacion_chk CHECK (clase = 'operativo' OR estado <> 'vigente' OR aprobado_por IS NOT NULL)
);

-- Propone una versión nueva (nunca se modifica una existente).
CREATE OR REPLACE FUNCTION ecai.parametro_proponer(p_clave text, p_valor jsonb, p_por text, p_motivo text DEFAULT NULL,
  p_clase text DEFAULT 'estrategico', p_alcance text DEFAULT 'global', p_desde date DEFAULT NULL, p_hasta date DEFAULT NULL,
  p_campana text DEFAULT NULL) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE v int;
BEGIN
  SELECT COALESCE(max(version), 0) + 1 INTO v FROM ecai.parametros_estrategia WHERE clave = p_clave;
  INSERT INTO ecai.parametros_estrategia (clave, version, valor, clase, alcance, vigente_desde, vigente_hasta, campana, motivo, propuesto_por)
  VALUES (p_clave, v, p_valor, p_clase, p_alcance, p_desde, p_hasta, p_campana, p_motivo, p_por);
  RETURN v;
END $$;

-- Aprueba una versión: los estratégicos exigen un aprobador activo con alcance «estrategia»; los operativos también
-- pueden aprobarse por el sistema. La versión vigente anterior del mismo alcance queda reemplazada.
CREATE OR REPLACE FUNCTION ecai.parametro_aprobar(p_clave text, p_version integer, p_persona text) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE r ecai.parametros_estrategia%ROWTYPE;
BEGIN
  SELECT * INTO r FROM ecai.parametros_estrategia WHERE clave = p_clave AND version = p_version;
  IF NOT FOUND THEN RAISE EXCEPTION 'Parámetro inexistente: % v%', p_clave, p_version; END IF;
  IF r.estado <> 'propuesto' THEN RAISE EXCEPTION 'La versión % de % no está propuesta (estado %)', p_version, p_clave, r.estado; END IF;
  IF r.clase = 'estrategico' AND NOT EXISTS (SELECT 1 FROM ecai.aprobadores WHERE persona = p_persona AND rol = 'aprobador' AND activo
                                               AND 'estrategia' = ANY (alcance)) THEN
    RAISE EXCEPTION 'Solo un aprobador de estrategia puede aprobar parámetros estratégicos' USING ERRCODE = 'insufficient_privilege';
  END IF;
  UPDATE ecai.parametros_estrategia SET estado = 'reemplazado'
   WHERE clave = p_clave AND estado = 'vigente' AND alcance = r.alcance AND campana IS NOT DISTINCT FROM r.campana;
  UPDATE ecai.parametros_estrategia SET estado = 'vigente', aprobado_por = p_persona, aprobado_en = now()
   WHERE id = r.id;
  RETURN jsonb_build_object('clave', p_clave, 'version', p_version, 'estado', 'vigente');
END $$;

-- Configuración efectiva por precedencia: campaña > temporal vigente > global. Con p_incluir_propuestos (solo pruebas)
-- agrega las claves que todavía no tienen versión vigente, marcadas como propuestas.
CREATE OR REPLACE FUNCTION ecai.parametros_vigentes(p_fecha date DEFAULT CURRENT_DATE, p_campana text DEFAULT NULL,
  p_incluir_propuestos boolean DEFAULT false) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH c AS (
    SELECT DISTINCT ON (clave) clave, version, valor, estado, alcance, clase
    FROM ecai.parametros_estrategia
    WHERE (estado = 'vigente'
           AND (alcance = 'global'
                OR (alcance = 'temporal' AND p_fecha BETWEEN vigente_desde AND vigente_hasta)
                OR (alcance = 'campana' AND campana = p_campana)))
       OR (p_incluir_propuestos AND estado = 'propuesto')
    ORDER BY clave, (estado = 'vigente') DESC,
             CASE alcance WHEN 'campana' THEN 1 WHEN 'temporal' THEN 2 ELSE 3 END, version DESC
  )
  SELECT COALESCE(jsonb_object_agg(clave, jsonb_build_object('valor', valor, 'version', version, 'estado', estado,
           'alcance', alcance, 'clase', clase)), '{}') FROM c;
$$;

-- Huella corta de la configuración usada (se guarda en cada versión de contenido).
CREATE OR REPLACE FUNCTION ecai.parametros_huella(p jsonb) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT 'parametros ' || left(md5(COALESCE(p, '{}')::text), 10) || ' (' ||
         COALESCE((SELECT string_agg(k || ' v' || (p->k->>'version') || CASE WHEN p->k->>'estado' = 'propuesto' THEN ' propuesto' ELSE '' END, ', ' ORDER BY k)
                   FROM jsonb_object_keys(p) k), '') || ')';
$$;

-- Valores iniciales ----------------------------------------------------------------------------------------------------
DO $s$
DECLARE g text := 'Gustavo (mensaje del 2026-12-29 20:25)';
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.parametros_estrategia) THEN RETURN; END IF;

  PERFORM ecai.parametro_proponer('editorial.extension_email',
    '{"consumidor final": {"min": 150, "max": 250}, "electricistas e instaladores": {"min": 250, "max": 400}, "unidad": "palabras del cuerpo del email", "naturaleza": "hipotesis inicial a validar con resultados"}',
    'claude', 'Extensión inicial pedida por Gustavo como hipótesis');
  PERFORM ecai.parametro_proponer('editorial.estructura',
    '{"apertura": "empezar con una situación, un problema o una pregunta relevante para el destinatario", "email_vs_articulo": "el email capta atención, despierta interés y deja una idea; no transmite todo lo investigado: lleva a un artículo ampliado", "recursos_visuales": "proponer recursos visuales que faciliten la comprensión", "estilo": "evitar el tono de manual técnico"}',
    'claude', 'Criterios editoriales pedidos por Gustavo');
  PERFORM ecai.parametro_proponer('editorial.enfoque_publico',
    '{"consumidor final": "situaciones cotidianas, lenguaje sencillo y comprensión visual", "electricistas e instaladores": "conocimientos prácticos que resulten interesantes incluso para electricistas con experiencia"}',
    'claude', 'Enfoque por público pedido por Gustavo');
  PERFORM ecai.parametro_proponer('revision.dimensiones',
    '{"tecnica": "exactitud contra las fuentes, seguridad, normativa y citas", "editorial_marketing": ["atencion", "interes", "conocimiento", "posicionamiento_marca", "claridad", "adecuacion_publico", "identidad_seccion"], "separadas": true}',
    'claude', 'Revisión técnica separada de la editorial y de marketing (pedido de Gustavo)');
  PERFORM ecai.parametro_proponer('publicacion.revision_tecnica',
    '{"obligatoria_para": ["seguridad eléctrica", "normativa", "dimensionamiento"], "responsable": null, "sin_responsable": "se puede desarrollar y probar, pero no publicar", "normativa_local": "confirmar con fichas públicas autorizadas de AEA únicamente"}',
    'claude', 'Reglas de Gustavo sobre revisión técnica humana y fuentes AEA');
  PERFORM ecai.parametro_aprobar(k, 1, 'Gustavo')
    FROM unnest(ARRAY['editorial.extension_email','editorial.estructura','editorial.enfoque_publico','revision.dimensiones','publicacion.revision_tecnica']) k;
  UPDATE ecai.parametros_estrategia SET aprobado_por = g WHERE version = 1 AND estado = 'vigente';

  -- Propuestas de Claude, sin aprobar todavía (se usan solo en pruebas).
  PERFORM ecai.parametro_proponer('editorial.secciones_identidad',
    '{"asignacion_prototipo": {"consumidor final": "electro_aprende", "electricistas e instaladores": "electro_lab"}, "electro_aprende": {"nombre": "Electro Aprende", "proposito": "enseña conceptos, uso seguro o buenas prácticas", "voz": "cercana, clara y tranquila; explica sin asustar y sin jerga", "marca_en_el_texto": "firma o encabezado Electro Aprende"}, "electro_lab": {"nombre": "Electro Lab", "proposito": "prueba o análisis de productos con datos reales", "voz": "de colega con oficio; va al detalle práctico que cambia el resultado en obra", "marca_en_el_texto": "firma o encabezado Electro Lab", "advertencia": "no inventar pruebas ni mediciones: si no hay datos reales propios, presentarlo como análisis de fichas y documentación"}}',
    'claude', 'Propuesta: voz de las secciones (taxonomía 2.2) y asignación para el prototipo');
  PERFORM ecai.parametro_proponer('editorial.extension_articulo',
    '{"min": 450, "max": 900, "unidad": "palabras"}', 'claude', 'Propuesta: extensión del artículo ampliado');
  PERFORM ecai.parametro_proponer('correccion.limites',
    '{"max_rondas_correccion": 2, "max_usd_por_contenido": 0.40, "umbral_promedio_editorial": 4.0, "corregir_si_tecnica": ["requiere_cambios", "rechazar"], "corregir_si_gravedad": ["alta", "media"]}',
    'claude', 'Valores iniciales de la ronda automática de corrección (a confirmar por Gustavo)', 'operativo');
  PERFORM ecai.parametro_aprobar('correccion.limites', 1, 'sistema');
  UPDATE ecai.parametros_estrategia SET aprobado_por = 'sistema (valor inicial operativo; confirmar con Gustavo)' WHERE clave = 'correccion.limites';
END $s$;

-- Revisiones: se distingue la técnica automática de la editorial y de marketing -----------------------------------------
ALTER TABLE ecai.contenido_revisiones DROP CONSTRAINT IF EXISTS contenido_revisiones_tipo_check;
ALTER TABLE ecai.contenido_revisiones ADD CONSTRAINT contenido_revisiones_tipo_check
  CHECK (tipo IN ('revision','revision_tecnica','revision_editorial','prueba_errores_sembrados'));
ALTER TABLE ecai.contenido_revisiones ADD COLUMN IF NOT EXISTS ronda integer NOT NULL DEFAULT 0;

-- Cierre tolerante de una ejecución con varias salidas (la ronda de corrección termina contenido por contenido).
CREATE OR REPLACE FUNCTION ecai.ejecucion_cerrar(p_ejecucion uuid, p_resumen jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE ecai.ejecuciones SET estado = CASE WHEN estado = 'en_curso' THEN 'ok' ELSE estado END,
         finalizada_en = now(), resumen = COALESCE(resumen, '{}') || COALESCE(p_resumen, '{}')
   WHERE id = p_ejecucion;
  RETURN jsonb_build_object('ejecucion_id', p_ejecucion,
    'costo_usd', (SELECT COALESCE(sum(costo_usd), 0) FROM ecai.consumo_ia WHERE ejecucion_id = p_ejecucion));
END $$;

-- Costo acumulado de un contenido en una ejecución (para el límite por contenido).
CREATE OR REPLACE FUNCTION ecai.contenido_costo(p_contenido bigint) RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT COALESCE(sum(costo_usd), 0) FROM ecai.contenido_versiones WHERE contenido_id = p_contenido;
$$;

-- Prompts v2 -----------------------------------------------------------------------------------------------------------
DO $p$
DECLARE ab text := repeat(chr(123), 2); ce text := repeat(chr(125), 2);
  comun text := 'Trabajás para Electro Content AI, el sistema editorial de Electro Misiones, una empresa argentina que quiere ser referente nacional en electricidad. Escribís en español rioplatense (vos). No consultás la tienda online, precios ni stock, y no mencionás precios, promociones ni enlaces a la tienda. Nunca inventás datos, normas, números de norma, valores técnicos, pruebas, mediciones ni casos reales: lo que no está en las fuentes no existe para vos.';
  esquema text := '{"publico": "...", "seccion": "código de la sección", "objetivo_editorial": "qué debe entender o hacer el lector, en una frase", "idea_central": "la única idea que el lector se tiene que llevar del email",
 "email": {"asunto": "hasta 55 caracteres, que despierte curiosidad", "asuntos_alternativos": ["...", "..."], "preheader": "hasta 90 caracteres",
           "cuerpo": "el email en Markdown, dentro de la extensión de los parámetros, que empieza con la situación, el problema o la pregunta, sin subtítulos de manual y con la identidad de la sección",
           "llamado_a_la_accion": "invitación a leer el artículo ampliado u otra acción no comercial"},
 "articulo": {"titulo": "...", "bajada": "una o dos frases", "cuerpo": "artículo ampliado en Markdown, con subtítulos, dentro de la extensión de los parámetros: desarrolla lo que el email no cuenta"},
 "recursos_visuales": [{"tipo": "ilustración | esquema | infografía | foto | tabla comparativa | video corto", "descripcion": "qué muestra exactamente", "ubicacion": "email | articulo", "objetivo": "qué ayuda a entender"}],
 "afirmaciones": [{"afirmacion": "cada dato técnico del email o del artículo", "fragmento_ids": [ids del dossier]}],
 "fuentes": [{"editor": "...", "titulo": "...", "url": "..."}],
 "observaciones_atendidas": [{"observacion": "...", "como_se_resolvio": "..."}],
 "requiere_revision_tecnica": true, "motivo_revision_tecnica": "..."}';
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'revisor.editorial') THEN RETURN; END IF;

  PERFORM ecai.prompt_publicar('redactor.contenido', 'redactor',
    comun || ' Sos el redactor. No escribís manuales: escribís para que te lean. El email es una puerta: capta la atención con una situación, un problema o una pregunta real del destinatario, despierta interés, deja una sola idea útil y lleva al artículo ampliado, donde se desarrolla el resto. Para consumidores finales: situaciones de la casa, lenguaje sencillo, frases cortas, y si usás un término técnico lo explicás con una imagen cotidiana; nunca indicás maniobras en el tablero y siempre derivás a un electricista matriculado. Para electricistas e instaladores: conocimiento práctico que sorprenda incluso a alguien con años de oficio (el error de campo frecuente, la verificación que se saltea, el dato de la ficha que confunde), con tono de colega. Construís marca: Electro Misiones como el referente que explica con claridad, sin vender. Respetás la extensión de los parámetros. Las citas van en afirmaciones y fuentes, nunca como números entre corchetes dentro del texto. Respondé solo con JSON.',
    replace(replace('Público: [[publico]]
Sección editorial: [[seccion]]
Parámetros editoriales vigentes:
[[parametros]]
Observaciones de la versión anterior que tenés que resolver (técnicas y de citas):
[[observaciones_previas]]
Dossier del investigador:
[[dossier]]

Escribí el email y su artículo ampliado. Devolvé este JSON:
' || esquema, '[[', ab), ']]', ce),
    '["publico","seccion","parametros","observaciones_previas","dossier"]',
    'v2 calidad editorial (pedido de Gustavo 2026-12-29): email corto + artículo, apertura con situación, recursos visuales, identidad de sección');

  PERFORM ecai.prompt_publicar('redactor.correccion', 'redactor',
    comun || ' Sos el redactor y corregís tu contenido a partir de dos revisiones independientes: la técnica (exactitud, seguridad, citas) y la editorial y de marketing (atención, interés, conocimiento, marca, claridad, público, sección). Resolvé todos los hallazgos de gravedad alta y media; los de gravedad baja, cuando mejoren el texto. Mantené lo que funciona. Si una sugerencia técnica y una editorial chocan, gana la exactitud técnica. No agregues datos que no estén en el dossier. Respondé solo con JSON.',
    replace(replace('Público: [[publico]]
Sección editorial: [[seccion]]
Parámetros editoriales vigentes:
[[parametros]]
Contenido actual:
[[contenido]]
Revisión técnica:
[[revision_tecnica]]
Revisión editorial y de marketing:
[[revision_editorial]]
Dossier del investigador:
[[dossier]]

Devolvé el contenido completo corregido, con este JSON (en observaciones_atendidas explicá qué cambiaste por cada hallazgo):
' || esquema, '[[', ab), ']]', ce),
    '["publico","seccion","parametros","contenido","revision_tecnica","revision_editorial","dossier"]',
    'v1 ronda automática de corrección');

  PERFORM ecai.prompt_publicar('revisor.editorial', 'revisor_independiente',
    comun || ' Sos el revisor editorial y de marketing: no escribiste el contenido y no lo reescribís. No revisás la exactitud técnica (lo hace otro revisor), salvo que algo sea confuso. Evaluás como el editor exigente de una marca que quiere ser referente nacional: si capta la atención, si genera interés, si transmite conocimiento útil, si construye posicionamiento sin vender, si es claro, si está bien pensado para su público y si respeta la identidad de la sección y los parámetros editoriales. Puntuás de 1 a 5 con criterio: un 5 es excepcional. Respondé solo con JSON.',
    replace(replace('Público previsto: [[publico]]
Sección editorial: [[seccion]]
Parámetros editoriales vigentes:
[[parametros]]
Medición automática de extensión: [[medicion]]
Contenido a revisar (JSON):
[[contenido]]

Devolvé este JSON:
{"veredicto": "listo_para_revision_humana | mejorable | rehacer",
 "puntajes": {"atencion": 1, "interes": 1, "conocimiento": 1, "posicionamiento_marca": 1, "claridad": 1, "adecuacion_publico": 1, "identidad_seccion": 1},
 "apertura_con_situacion": true, "email_distinto_del_articulo": true, "extension_respetada": true, "recursos_visuales_utiles": true,
 "hallazgos": [{"tipo": "atencion | interes | conocimiento | marca | claridad | publico | extension | seccion | visual | otro", "gravedad": "alta | media | baja",
                "texto_original": "cita exacta", "problema": "...", "sugerencia": "..."}],
 "fortalezas": ["..."], "resumen": "3 a 5 líneas para Gustavo"}', '[[', ab), ']]', ce),
    '["publico","seccion","parametros","medicion","contenido"]', 'v1 revisión editorial y de marketing');
END $p$;

GRANT SELECT, INSERT, UPDATE ON ecai.parametros_estrategia TO ecai_rw;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA ecai TO ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('020', 'Etapa 3: parámetros versionados, revisión editorial separada, prompts v2 y ronda de corrección')
ON CONFLICT (version) DO NOTHING;
COMMIT;
