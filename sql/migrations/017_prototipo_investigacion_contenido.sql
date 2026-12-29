-- Electro Content AI · Migración 017 · Etapa 3, Fase B: prototipo de investigación y contenido (2026-12-29)
-- Pedido de Gustavo (2026-12-29): investigar termomagnéticos vs diferenciales y generar dos contenidos (consumidor final;
-- electricistas e instaladores) con fuentes verificables, objetivo editorial, asunto, contenido y revisión independiente.
-- No se envía ni publica nada. El revisor usa un modelo distinto del redactor (gpt-6.2-sol vs gpt-6.1-terra).
-- Sin llaves dobles literales (ADR-004): las variables de las plantillas se escriben [[x]] y se convierten al guardar.
BEGIN;

-- Rol del revisor independiente: modelo distinto del redactor. gpt-6 solo acepta la temperatura por defecto.
INSERT INTO ecai.modelos (rol, modelo, temperatura, max_tokens_salida, precio_input_1m, precio_cached_1m, precio_output_1m, activo, notas)
VALUES ('revisor_independiente', 'gpt-6.2-sol', NULL, 4000, 2.00, 0.10, 10.00, true,
        'Revisión independiente de contenidos: modelo distinto del redactor (decisión de Gustavo 2026-12-29)')
ON CONFLICT (rol) DO NOTHING;

-- Revisiones automáticas (independientes) de cada versión de contenido. No reemplazan la revisión técnica humana.
CREATE TABLE IF NOT EXISTS ecai.contenido_revisiones (
  id            bigserial PRIMARY KEY,
  contenido_id  bigint REFERENCES ecai.contenidos(id),
  version       integer,
  hash          text,
  tipo          text NOT NULL DEFAULT 'revision' CHECK (tipo IN ('revision','prueba_errores_sembrados')),
  revisor       text NOT NULL,
  modelo        text,
  veredicto     text,
  puntaje       numeric(4,1),
  hallazgos     jsonb NOT NULL DEFAULT '[]',
  detalle       jsonb NOT NULL DEFAULT '{}',
  ejecucion_id  uuid REFERENCES ecai.ejecuciones(id),
  creado_en     timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT contenido_revisiones_version_chk CHECK (tipo = 'prueba_errores_sembrados' OR (contenido_id IS NOT NULL AND version IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS contenido_revisiones_contenido_idx ON ecai.contenido_revisiones (contenido_id, version);

CREATE OR REPLACE FUNCTION ecai.contenido_revision_guardar(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE cid bigint := NULLIF(p->>'contenido_id', '')::bigint; v int := NULLIF(p->>'version', '')::int; h text; rid bigint;
        a jsonb;
BEGIN
  IF cid IS NOT NULL THEN
    SELECT hash INTO h FROM ecai.contenido_versiones WHERE contenido_id = cid AND version = v;
    IF h IS NULL THEN RAISE EXCEPTION 'Versión inexistente: contenido % v%', cid, v; END IF;
  END IF;
  INSERT INTO ecai.contenido_revisiones (contenido_id, version, hash, tipo, revisor, modelo, veredicto, puntaje, hallazgos, detalle, ejecucion_id)
  VALUES (cid, v, h, COALESCE(p->>'tipo', 'revision'), COALESCE(p->>'revisor', 'revisor_independiente'), p->>'modelo',
          p->>'veredicto', NULLIF(p->>'puntaje', '')::numeric, COALESCE(p->'hallazgos', '[]'), COALESCE(p->'detalle', '{}'),
          NULLIF(p->>'ejecucion_id', '')::uuid)
  RETURNING id INTO rid;
  -- Marca qué afirmaciones el revisor encontró respaldadas por los fragmentos citados.
  IF cid IS NOT NULL THEN
    FOR a IN SELECT * FROM jsonb_array_elements(COALESCE(p->'afirmaciones_verificadas', '[]')) LOOP
      UPDATE ecai.contenido_afirmaciones ca SET verificada = (a->>'respaldada')::boolean, nota = a->>'nota'
       WHERE ca.contenido_id = cid AND ca.version = v AND ca.n = NULLIF(a->>'n', '')::int;
    END LOOP;
    UPDATE ecai.contenidos SET estado = 'pendiente_aprobacion' WHERE id = cid AND estado IN ('borrador','en_revision');
  END IF;
  RETURN jsonb_build_object('ok', true, 'revision_id', rid, 'hash', h);
END $$;

-- Fragmentos por id (para que el revisor vea exactamente lo que cita el contenido).
CREATE OR REPLACE FUNCTION ecai.fragmentos_obtener(p_ids bigint[]) RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('fragmento_id', g.id, 'url', f.url, 'editor', f.editor, 'titulo', f.titulo, 'texto', g.texto) ORDER BY g.id), '[]')
  FROM ecai.fuente_fragmentos g JOIN ecai.fuentes f ON f.id = g.fuente_id WHERE g.id = ANY (p_ids);
$$;

-- Resumen de fuentes disponibles para el investigador.
CREATE OR REPLACE FUNCTION ecai.fuentes_resumen() RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object('editor', f.editor, 'dominio', f.dominio, 'titulo', f.titulo, 'tipo', f.tipo_documento,
           'fragmentos', (SELECT count(*) FROM ecai.fuente_fragmentos g WHERE g.fuente_id = f.id AND g.vigente)) ORDER BY f.id), '[]')
  FROM ecai.fuentes f WHERE f.estado = 'vigente';
$$;

-- Prompts del prototipo ------------------------------------------------------------------------------------------------
DO $p$
DECLARE ab text := repeat(chr(123), 2); ce text := repeat(chr(125), 2);
  comun text := 'Trabajás para Electro Content AI, el sistema editorial de Electro Misiones, una empresa argentina que quiere ser referente nacional en electricidad. Escribís en español rioplatense. No consultás la tienda online, precios ni stock, y no mencionás precios, promociones ni enlaces a la tienda. Nunca inventás datos, normas, números de norma ni valores técnicos: lo que no está en las fuentes no existe para vos.';
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'investigador.plan') THEN RETURN; END IF;

  PERFORM ecai.prompt_publicar('investigador.plan', 'investigador',
    comun || ' Sos el agente investigador: investigás, no redactás. Herramientas que podés pedir: buscar_fuentes(consulta), que busca por palabras en documentos oficiales ya incorporados (AEA, IRAM y fabricantes aprobados); proponer_fuente(url, editor, motivo), para sugerir una fuente nueva que solo se usará si Gustavo la aprueba. Respondé solo con JSON.',
    replace(replace('Tema a investigar: [[tema]]
Públicos: [[publicos]]
Documentos disponibles: [[fuentes]]

Planificá la búsqueda. Devolvé este JSON:
{"razonamiento": "dos o tres frases sobre qué necesitás averiguar y por qué",
 "consultas": ["entre 5 y 8 consultas de 2 a 4 palabras para buscar_fuentes, cubriendo definiciones, funcionamiento, diferencias, sensibilidad, curvas, errores comunes, mantenimiento y normativa"],
 "fuentes_a_proponer": [{"url": "...", "editor": "...", "motivo": "qué aportaría"}]}
Proponé fuentes solo si faltan organismos clave (por ejemplo AEA o IRAM) y conocés una URL oficial; si no, dejá la lista vacía.', '[[', ab), ']]', ce),
    '["tema","publicos","fuentes"]', 'v1 prototipo Etapa 3: plan de búsqueda del investigador');

  PERFORM ecai.prompt_publicar('investigador.dossier', 'investigador',
    comun || ' Sos el agente investigador. Armás dossiers con evidencia: cada afirmación lleva los fragmento_id que la respaldan. Separás hechos con fuente de oportunidades e ideas. Señalás cuando una fuente es de otro país (España, Colombia, México, etc.) y puede no coincidir con la práctica o la normativa argentina. Respondé solo con JSON.',
    replace(replace('Tema: [[tema]]
Públicos: [[publicos]]
Ronda de investigación: [[ronda]] (máximo 2)
Resultados de buscar_fuentes (fragmentos con su fragmento_id, editor y URL):
[[observaciones]]

Si es la ronda 1 y falta información importante, podés pedir hasta 4 consultas extra. Devolvé este JSON:
{"necesita_mas": true o false, "consultas_extra": ["..."],
 "dossier": {
   "tema": "...", "resumen": "5 a 8 líneas",
   "hechos": [{"afirmacion": "una idea verificable", "fragmento_ids": [ids], "publico": "ambos|consumidor|instalador"}],
   "diferencias_clave": [{"aspecto": "...", "termomagnetico": "...", "diferencial": "...", "fragmento_ids": [ids]}],
   "errores_comunes": [{"error": "...", "por_que_es_un_riesgo": "...", "fragmento_ids": [ids]}],
   "normativa_mencionada": [{"referencia": "tal como aparece en la fuente", "fragmento_ids": [ids], "nota": "alcance o país"}],
   "necesidades_de_la_audiencia": {"consumidor": ["dudas o problemas típicos"], "instalador": ["..."]},
   "oportunidades_editoriales": ["ideas de contenido, tendencias o novedades detectadas en las fuentes"],
   "tipos_de_producto_relacionados": ["tipos genéricos de producto, sin precios ni enlaces"],
   "propuestas_de_contenido": [{"publico": "consumidor|instalador", "angulo": "...", "objetivo_editorial": "..."}],
   "vacios": ["lo que las fuentes no cubren o cubren solo para otro país"],
   "fuentes_usadas": [{"url": "...", "editor": "..."}]}}
Usá solo fragmento_id que aparezcan arriba. En la ronda 2 poné necesita_mas en false.', '[[', ab), ']]', ce),
    '["tema","publicos","ronda","observaciones"]', 'v1 prototipo Etapa 3: dossier con evidencia');

  PERFORM ecai.prompt_publicar('redactor.contenido', 'redactor',
    comun || ' Sos el redactor. Escribís correos educativos, no promocionales, que construyen confianza y autoridad. Usás solo los hechos del dossier y citás sus fragmento_id. Para consumidores finales: lenguaje simple, ejemplos de la casa, sin instrucciones para manipular el tablero; recomendás siempre a un electricista matriculado para instalar o cambiar protecciones. Para electricistas e instaladores: precisión técnica, criterios de selección y verificación, sin simplificar de más. Respondé solo con JSON.',
    replace(replace('Público: [[publico]]
Orientación editorial: [[orientacion]]
Dossier del investigador:
[[dossier]]

Escribí un correo para ese público. Devolvé este JSON:
{"publico": "...", "objetivo_editorial": "qué debe entender o hacer el lector, en una frase",
 "asunto": "hasta 60 caracteres", "asuntos_alternativos": ["...", "..."], "preheader": "hasta 90 caracteres",
 "cuerpo": "el correo completo en Markdown, entre 350 y 600 palabras, con subtítulos y una sección final de fuentes",
 "llamado_a_la_accion": "acción no comercial (leer, revisar, consultar a un profesional, guardar la guía)",
 "afirmaciones": [{"afirmacion": "cada dato técnico que aparece en el cuerpo", "fragmento_ids": [ids del dossier]}],
 "fuentes": [{"editor": "...", "titulo": "...", "url": "..."}],
 "requiere_revision_tecnica": true, "motivo_revision_tecnica": "por qué lo debe revisar una persona técnica"}', '[[', ab), ']]', ce),
    '["publico","orientacion","dossier"]', 'v1 prototipo Etapa 3: correo educativo con afirmaciones citadas');

  PERFORM ecai.prompt_publicar('revisor.contenido', 'revisor_independiente',
    comun || ' Sos el revisor independiente: no escribiste el contenido y no lo reescribís. Verificás cada afirmación contra los fragmentos citados, buscás errores técnicos, riesgos de seguridad, afirmaciones sin respaldo, consejos peligrosos, confusiones entre funciones de los dispositivos, valores incorrectos y problemas de tono o de adecuación al público. Sos exigente: ante la duda, lo marcás. Respondé solo con JSON.',
    replace(replace('Público previsto: [[publico]]
Contenido a revisar (JSON):
[[contenido]]
Fragmentos de las fuentes citadas:
[[fragmentos]]

Devolvé este JSON:
{"veredicto": "aprobable_con_revision_tecnica | requiere_cambios | rechazar", "puntaje": 0 a 10,
 "hallazgos": [{"tipo": "error_tecnico | afirmacion_sin_fuente | fuente_no_respalda | riesgo_seguridad | normativa | publico_inadecuado | tono | otro",
                "gravedad": "alta | media | baja", "texto_original": "cita exacta", "problema": "...", "sugerencia": "..."}],
 "afirmaciones_verificadas": [{"n": número de la afirmación empezando en 1, "respaldada": true o false, "nota": "..."}],
 "resumen": "3 a 5 líneas para Gustavo"}', '[[', ab), ']]', ce),
    '["publico","contenido","fragmentos"]', 'v1 prototipo Etapa 3: revisión independiente contra fuentes');
END $p$;

GRANT SELECT, INSERT, UPDATE ON ecai.contenido_revisiones TO ecai_rw;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA ecai TO ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('017', 'Etapa 3: prompts del prototipo, revisor independiente y revisiones de contenido')
ON CONFLICT (version) DO NOTHING;
COMMIT;
