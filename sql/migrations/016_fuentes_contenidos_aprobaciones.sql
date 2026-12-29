-- Electro Content AI · Migración 016 · Etapa 3, Fase A: fuentes, registro, versiones de contenido y aprobaciones (2026-12-29)
-- Aprobado por Gustavo el 2026-12-29: Etapa 3 con presupuesto de pruebas de US$ 5 y corte mensual de US$ 18.
--  1. Dominios de fuentes: aprobados (AEA, IRAM y fabricantes), propuestos por el Investigador, rechazados y BLOQUEADOS
--     (el ecommerce). Ninguna herramienta puede descargar de un dominio que no esté aprobado.
--  2. Fuentes y fragmentos con búsqueda de texto en español (sin costo de IA, sin salir a internet al buscar).
--  3. Contenidos con versiones inmutables (huella md5 del cuerpo) y afirmaciones vinculadas a fragmentos de fuente.
--  4. Aprobadores con roles (aprobador, revisor técnico) y aprobaciones atadas a la huella exacta de la versión.
--     Contenidos de seguridad eléctrica, normativa o dimensionamiento: sin revisión técnica humana no se pueden aprobar.
--  5. Presupuesto de pruebas de la Etapa 3 (US$ 5) sumado al corte mensual existente.
BEGIN;

-- 1. Dominios ------------------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ecai.fuente_dominios (
  dominio       text PRIMARY KEY CHECK (dominio = lower(dominio) AND dominio !~ '^www\.'),
  editor        text NOT NULL,
  tipo          text NOT NULL CHECK (tipo IN ('normativa','fabricante','organismo','medio','otro')),
  estado        text NOT NULL CHECK (estado IN ('aprobado','propuesto','rechazado','bloqueado')),
  licencia_nota text,
  motivo        text,
  propuesto_por text,
  aprobado_por  text,
  actualizado_en timestamptz NOT NULL DEFAULT now()
);

INSERT INTO ecai.fuente_dominios (dominio, editor, tipo, estado, licencia_nota, aprobado_por) VALUES
 ('aea.org.ar', 'Asociación Electrotécnica Argentina', 'normativa', 'aprobado', 'La Reglamentación AEA es paga: solo páginas y documentos de acceso público; nunca reproducir el texto de la norma.', 'Gustavo 2026-12-29'),
 ('iram.org.ar', 'IRAM', 'normativa', 'aprobado', 'Las normas IRAM son pagas: solo fichas y páginas públicas; nunca reproducir el texto de la norma.', 'Gustavo 2026-12-29'),
 ('se.com', 'Schneider Electric', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('siemens.com', 'Siemens', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('abb.com', 'ABB', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('cambre.com.ar', 'Cambre', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('steck.com.ar', 'Steck', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('genrod.com.ar', 'Genrod', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('ledvance.com', 'Ledvance', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('ledvance.com.ar', 'Ledvance Argentina', 'fabricante', 'aprobado', 'Material público del fabricante; citar la fuente.', 'Gustavo 2026-12-29'),
 ('electromisiones.com.ar', 'Electro Misiones (ecommerce)', 'otro', 'bloqueado', 'Prohibido: la continuidad del ecommerce tiene prioridad absoluta.', 'Gustavo 2026-12-21'),
 ('electro.com.ar', 'Electro Misiones', 'otro', 'bloqueado', 'Prohibido por la misma regla del ecommerce.', 'Gustavo 2026-12-21')
ON CONFLICT (dominio) DO NOTHING;

-- Host normalizado de una URL (sin esquema, puerto, www ni ruta).
CREATE OR REPLACE FUNCTION ecai.url_dominio(p_url text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT regexp_replace(lower(split_part(split_part(split_part(regexp_replace(COALESCE(p_url, ''), '^[a-zA-Z]+://', ''), '/', 1), '?', 1), ':', 1)), '^www\.', '');
$$;

-- Decide si una URL se puede descargar. Un subdominio hereda el estado de su dominio (bloqueado gana siempre).
CREATE OR REPLACE FUNCTION ecai.fuente_url_permitida(p_url text) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH h AS (SELECT ecai.url_dominio(p_url) AS host),
  m AS (SELECT d.* FROM ecai.fuente_dominios d, h WHERE h.host = d.dominio OR h.host LIKE '%.' || d.dominio)
  SELECT jsonb_build_object(
    'url', p_url, 'host', (SELECT host FROM h),
    'dominio', (SELECT dominio FROM m ORDER BY (estado = 'bloqueado') DESC, length(dominio) DESC LIMIT 1),
    'permitida', p_url ~* '^https://' AND EXISTS (SELECT 1 FROM m WHERE estado = 'aprobado') AND NOT EXISTS (SELECT 1 FROM m WHERE estado = 'bloqueado'),
    'motivo', CASE WHEN EXISTS (SELECT 1 FROM m WHERE estado = 'bloqueado') THEN 'dominio_bloqueado'
                   WHEN p_url !~* '^https://' THEN 'solo_https'
                   WHEN NOT EXISTS (SELECT 1 FROM m) THEN 'dominio_no_aprobado'
                   WHEN NOT EXISTS (SELECT 1 FROM m WHERE estado = 'aprobado') THEN 'dominio_' || (SELECT estado FROM m LIMIT 1)
                   ELSE 'ok' END);
$$;

-- El Investigador propone dominios o documentos nuevos; quedan en estado propuesto hasta que una persona decida.
CREATE OR REPLACE FUNCTION ecai.fuente_proponer(p_url text, p_editor text, p_tipo text, p_motivo text, p_por text) RETURNS text
LANGUAGE plpgsql AS $$
DECLARE d text := ecai.url_dominio(p_url); est text;
BEGIN
  SELECT estado INTO est FROM ecai.fuente_dominios WHERE dominio = d;
  IF est IS NOT NULL THEN RETURN est; END IF;
  INSERT INTO ecai.fuente_dominios (dominio, editor, tipo, estado, motivo, propuesto_por)
  VALUES (d, COALESCE(p_editor, d), COALESCE(p_tipo, 'otro'), 'propuesto', p_motivo, p_por);
  RETURN 'propuesto';
END $$;

-- 2. Fuentes y fragmentos --------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ecai.fuentes (
  id            bigserial PRIMARY KEY,
  url           text NOT NULL UNIQUE,
  dominio       text NOT NULL REFERENCES ecai.fuente_dominios(dominio),
  titulo        text,
  editor        text,
  tipo_documento text,
  publicado_en  date,
  descargado_en timestamptz NOT NULL DEFAULT now(),
  licencia      text,
  texto         text NOT NULL,
  hash_texto    text GENERATED ALWAYS AS (md5(texto)) STORED,
  caracteres    integer GENERATED ALWAYS AS (length(texto)) STORED,
  estado        text NOT NULL DEFAULT 'vigente' CHECK (estado IN ('vigente','retirada')),
  ejecucion_id  uuid REFERENCES ecai.ejecuciones(id)
);

CREATE TABLE IF NOT EXISTS ecai.fuente_fragmentos (
  id        bigserial PRIMARY KEY,
  fuente_id bigint NOT NULL REFERENCES ecai.fuentes(id),
  orden     integer NOT NULL,
  texto     text NOT NULL,
  tsv       tsvector GENERATED ALWAYS AS (to_tsvector('spanish', texto)) STORED,
  vigente   boolean NOT NULL DEFAULT true,
  UNIQUE (fuente_id, orden)
);
CREATE INDEX IF NOT EXISTS fuente_fragmentos_tsv ON ecai.fuente_fragmentos USING gin (tsv);

-- Guarda una fuente descargada. Rechaza dominios no aprobados. Si el texto no cambió, no hace nada.
-- Divide el texto en fragmentos de hasta ~900 caracteres respetando párrafos.
CREATE OR REPLACE FUNCTION ecai.fuente_registrar(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  chk jsonb := ecai.fuente_url_permitida(p->>'url');
  fid bigint; viejo text; par text; buf text := ''; n int := 0;
  txt text := btrim(regexp_replace(COALESCE(p->>'texto', ''), E'[ \t]+', ' ', 'g'));
BEGIN
  IF NOT (chk->>'permitida')::boolean THEN
    RETURN jsonb_build_object('ok', false, 'motivo', chk->>'motivo', 'url', p->>'url');
  END IF;
  IF length(txt) < 200 THEN RETURN jsonb_build_object('ok', false, 'motivo', 'texto_insuficiente', 'url', p->>'url'); END IF;
  SELECT id, hash_texto INTO fid, viejo FROM ecai.fuentes WHERE url = p->>'url';
  IF fid IS NOT NULL AND viejo = md5(txt) THEN RETURN jsonb_build_object('ok', true, 'fuente_id', fid, 'sin_cambios', true); END IF;
  IF fid IS NULL THEN
    INSERT INTO ecai.fuentes (url, dominio, titulo, editor, tipo_documento, publicado_en, licencia, texto, ejecucion_id)
    VALUES (p->>'url', chk->>'dominio', p->>'titulo', COALESCE(p->>'editor', (SELECT editor FROM ecai.fuente_dominios WHERE dominio = chk->>'dominio')),
            p->>'tipo_documento', NULLIF(p->>'publicado_en', '')::date,
            COALESCE(p->>'licencia', (SELECT licencia_nota FROM ecai.fuente_dominios WHERE dominio = chk->>'dominio')), txt, NULLIF(p->>'ejecucion_id', '')::uuid)
    RETURNING id INTO fid;
  ELSE
    UPDATE ecai.fuentes SET texto = txt, titulo = COALESCE(p->>'titulo', titulo), descargado_en = now() WHERE id = fid;
    UPDATE ecai.fuente_fragmentos SET vigente = false WHERE fuente_id = fid;
    n := (SELECT COALESCE(max(orden), 0) FROM ecai.fuente_fragmentos WHERE fuente_id = fid);
  END IF;
  FOREACH par IN ARRAY regexp_split_to_array(txt, E'\n\s*\n|\n') LOOP
    par := btrim(par);
    CONTINUE WHEN par = '';
    IF length(buf) + length(par) > 900 AND buf <> '' THEN
      n := n + 1; INSERT INTO ecai.fuente_fragmentos (fuente_id, orden, texto) VALUES (fid, n, buf); buf := '';
    END IF;
    buf := CASE WHEN buf = '' THEN left(par, 1800) ELSE buf || E'\n' || left(par, 1800) END;
  END LOOP;
  IF buf <> '' THEN n := n + 1; INSERT INTO ecai.fuente_fragmentos (fuente_id, orden, texto) VALUES (fid, n, buf); END IF;
  RETURN jsonb_build_object('ok', true, 'fuente_id', fid, 'fragmentos', (SELECT count(*) FROM ecai.fuente_fragmentos WHERE fuente_id = fid AND vigente));
END $$;

-- Búsqueda en fuentes aprobadas y vigentes. Devuelve fragmentos con su URL, editor y licencia.
CREATE OR REPLACE FUNCTION ecai.fuentes_buscar(p_consulta text, p_limite integer DEFAULT 8, p_dominios text[] DEFAULT NULL) RETURNS jsonb
LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(r ORDER BY r.rank DESC), '[]'::jsonb) FROM (
    SELECT g.id AS fragmento_id, f.id AS fuente_id, f.url, f.titulo, f.editor, f.licencia, g.texto,
           round(ts_rank_cd(g.tsv, q)::numeric, 4) AS rank
    FROM ecai.fuente_fragmentos g JOIN ecai.fuentes f ON f.id = g.fuente_id
    JOIN ecai.fuente_dominios d ON d.dominio = f.dominio AND d.estado = 'aprobado',
         websearch_to_tsquery('spanish', p_consulta) q
    WHERE g.vigente AND f.estado = 'vigente' AND g.tsv @@ q AND (p_dominios IS NULL OR f.dominio = ANY (p_dominios))
    ORDER BY ts_rank_cd(g.tsv, q) DESC
    LIMIT LEAST(GREATEST(COALESCE(p_limite, 8), 1), 20)) r;
$$;

-- Registro de cada llamada a herramienta (la tabla herramientas_log existe desde la 001).
CREATE OR REPLACE FUNCTION ecai.herramienta_registrar(p jsonb) RETURNS bigint LANGUAGE sql AS $$
  INSERT INTO ecai.herramientas_log (ejecucion_id, herramienta, agente, parametros, ok, resultados, fuentes, error, duracion_ms)
  VALUES (NULLIF(p->>'ejecucion_id', '')::uuid, p->>'herramienta', p->>'agente', COALESCE(p->'parametros', '{}'), COALESCE((p->>'ok')::boolean, false),
          (p->>'resultados')::int, COALESCE(p->'fuentes', '[]'), p->>'error', (p->>'duracion_ms')::int)
  RETURNING id;
$$;

-- 3. Contenidos, versiones y afirmaciones ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ecai.contenidos (
  id          bigserial PRIMARY KEY,
  tipo        text NOT NULL CHECK (tipo IN ('dossier','borrador')),
  tema        text NOT NULL,
  publico     text,
  objetivo    text,
  dossier_id  bigint REFERENCES ecai.contenidos(id),
  estado      text NOT NULL DEFAULT 'borrador' CHECK (estado IN ('borrador','en_revision','pendiente_aprobacion','aprobado','rechazado','cambios_pedidos')),
  requiere_revision_tecnica boolean NOT NULL DEFAULT false,
  motivo_revision_tecnica text,
  modo_prueba boolean NOT NULL DEFAULT true,
  creado_en   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ecai.contenido_versiones (
  contenido_id bigint NOT NULL REFERENCES ecai.contenidos(id),
  version      integer NOT NULL CHECK (version > 0),
  cuerpo       jsonb NOT NULL,
  hash         text GENERATED ALWAYS AS (md5(cuerpo::text)) STORED,
  parametros_version text,
  creado_por   text NOT NULL,
  modelo       text,
  costo_usd    numeric(12,6),
  ejecucion_id uuid REFERENCES ecai.ejecuciones(id),
  creado_en    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (contenido_id, version)
);

CREATE TABLE IF NOT EXISTS ecai.contenido_afirmaciones (
  contenido_id bigint NOT NULL,
  version      integer NOT NULL,
  n            integer NOT NULL,
  afirmacion   text NOT NULL,
  fragmento_ids bigint[] NOT NULL DEFAULT '{}',
  verificada   boolean,
  nota         text,
  PRIMARY KEY (contenido_id, version, n),
  FOREIGN KEY (contenido_id, version) REFERENCES ecai.contenido_versiones(contenido_id, version)
);

-- Crea el contenido si hace falta y guarda una versión nueva (nunca sobrescribe). Una versión nueva deja sin efecto
-- las aprobaciones anteriores del mismo contenido y lo vuelve a pendiente si estaba aprobado.
-- p: {contenido_id?, tipo, tema, publico, objetivo, dossier_id, requiere_revision_tecnica, motivo_revision_tecnica,
--     cuerpo, creado_por, modelo, costo_usd, ejecucion_id, parametros_version, afirmaciones:[{afirmacion, fragmento_ids}]}
CREATE OR REPLACE FUNCTION ecai.contenido_version_guardar(p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE cid bigint := NULLIF(p->>'contenido_id', '')::bigint; v int; h text; a jsonb; i int := 0;
BEGIN
  IF cid IS NULL THEN
    INSERT INTO ecai.contenidos (tipo, tema, publico, objetivo, dossier_id, requiere_revision_tecnica, motivo_revision_tecnica, modo_prueba)
    VALUES (p->>'tipo', p->>'tema', p->>'publico', p->>'objetivo', NULLIF(p->>'dossier_id', '')::bigint,
            COALESCE((p->>'requiere_revision_tecnica')::boolean, false), p->>'motivo_revision_tecnica', ecai.modo_prueba())
    RETURNING id INTO cid;
  ELSE
    UPDATE ecai.contenidos SET requiere_revision_tecnica = requiere_revision_tecnica OR COALESCE((p->>'requiere_revision_tecnica')::boolean, false)
    WHERE id = cid;
  END IF;
  v := COALESCE((SELECT max(version) FROM ecai.contenido_versiones WHERE contenido_id = cid), 0) + 1;
  INSERT INTO ecai.contenido_versiones (contenido_id, version, cuerpo, parametros_version, creado_por, modelo, costo_usd, ejecucion_id)
  VALUES (cid, v, p->'cuerpo', p->>'parametros_version', COALESCE(p->>'creado_por', 'sistema'), p->>'modelo', (p->>'costo_usd')::numeric,
          NULLIF(p->>'ejecucion_id', '')::uuid)
  RETURNING hash INTO h;
  FOR a IN SELECT * FROM jsonb_array_elements(COALESCE(p->'afirmaciones', '[]')) LOOP
    i := i + 1;
    INSERT INTO ecai.contenido_afirmaciones (contenido_id, version, n, afirmacion, fragmento_ids)
    VALUES (cid, v, i, a->>'afirmacion', COALESCE(ARRAY(SELECT jsonb_array_elements_text(a->'fragmento_ids'))::bigint[], '{}'));
  END LOOP;
  UPDATE ecai.aprobaciones SET invalidada_en = now()
   WHERE objeto_tipo = 'contenido' AND objeto_id = cid::text AND invalidada_en IS NULL AND version < v;
  UPDATE ecai.contenidos SET estado = CASE WHEN estado = 'aprobado' THEN 'pendiente_aprobacion' WHEN estado IN ('rechazado','cambios_pedidos') THEN 'borrador' ELSE estado END
   WHERE id = cid;
  RETURN jsonb_build_object('contenido_id', cid, 'version', v, 'hash', h, 'afirmaciones', i);
END $$;

-- 4. Aprobadores y aprobaciones ------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ecai.aprobadores (
  persona  text NOT NULL,
  rol      text NOT NULL CHECK (rol IN ('aprobador','revisor_tecnico')),
  alcance  text[] NOT NULL DEFAULT '{contenido}',
  activo   boolean NOT NULL DEFAULT true,
  alta_por text NOT NULL,
  alta_en  timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (persona, rol)
);
INSERT INTO ecai.aprobadores (persona, rol, alcance, alta_por) VALUES
 ('Gustavo', 'aprobador', '{estrategia,calendario,contenido}', 'Gustavo 2026-12-29')
ON CONFLICT DO NOTHING;

ALTER TABLE ecai.aprobaciones ADD COLUMN IF NOT EXISTS version integer;
ALTER TABLE ecai.aprobaciones ADD COLUMN IF NOT EXISTS rol text NOT NULL DEFAULT 'aprobador';

-- Registra una decisión humana sobre la versión exacta (la huella debe coincidir). Reglas:
--  * la persona debe estar activa con ese rol y alcance;
--  * un contenido que requiere revisión técnica no se puede aprobar sin una revisión técnica aprobada de la MISMA huella;
--  * una versión que no es la última no se puede aprobar.
CREATE OR REPLACE FUNCTION ecai.contenido_decidir(p_contenido bigint, p_version integer, p_hash text, p_persona text, p_rol text,
                                                  p_decision text, p_comentario text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE h text; ultima int; c ecai.contenidos%ROWTYPE;
BEGIN
  SELECT * INTO c FROM ecai.contenidos WHERE id = p_contenido;
  IF NOT FOUND THEN RAISE EXCEPTION 'contenido % inexistente', p_contenido; END IF;
  IF NOT EXISTS (SELECT 1 FROM ecai.aprobadores WHERE persona = p_persona AND rol = p_rol AND activo AND 'contenido' = ANY (alcance)) THEN
    RAISE EXCEPTION 'persona sin permiso: % como %', p_persona, p_rol USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT hash INTO h FROM ecai.contenido_versiones WHERE contenido_id = p_contenido AND version = p_version;
  IF h IS NULL OR h <> p_hash THEN RAISE EXCEPTION 'la huella no coincide con la versión %', p_version USING ERRCODE = 'check_violation'; END IF;
  ultima := (SELECT max(version) FROM ecai.contenido_versiones WHERE contenido_id = p_contenido);
  IF p_version <> ultima THEN RAISE EXCEPTION 'solo se decide sobre la última versión (%)', ultima USING ERRCODE = 'check_violation'; END IF;
  IF p_rol = 'aprobador' AND p_decision = 'aprobado' AND c.requiere_revision_tecnica AND NOT EXISTS (
       SELECT 1 FROM ecai.aprobaciones WHERE objeto_tipo = 'contenido' AND objeto_id = p_contenido::text AND hash_contenido = p_hash
         AND rol = 'revisor_tecnico' AND decision = 'aprobado' AND invalidada_en IS NULL) THEN
    RAISE EXCEPTION 'requiere revisión técnica humana aprobada de esta versión' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO ecai.aprobaciones (objeto_tipo, objeto_id, hash_contenido, decision, comentario, decidido_por, version, rol)
  VALUES ('contenido', p_contenido::text, p_hash, p_decision, p_comentario, p_persona, p_version, p_rol);
  UPDATE ecai.contenidos SET estado = CASE
      WHEN p_decision = 'cambios' THEN 'cambios_pedidos'
      WHEN p_decision = 'rechazado' THEN 'rechazado'
      WHEN p_rol = 'aprobador' THEN 'aprobado'
      ELSE 'pendiente_aprobacion' END
   WHERE id = p_contenido;
  RETURN jsonb_build_object('ok', true, 'estado', (SELECT estado FROM ecai.contenidos WHERE id = p_contenido));
END $$;

CREATE OR REPLACE VIEW ecai.v_contenidos AS
SELECT c.id, c.tipo, c.tema, c.publico, c.objetivo, c.estado, c.requiere_revision_tecnica, c.dossier_id, v.version, v.hash,
       v.creado_por, v.modelo, v.costo_usd, v.creado_en,
       (SELECT count(*) FROM ecai.contenido_afirmaciones a WHERE a.contenido_id = c.id AND a.version = v.version) AS afirmaciones,
       (SELECT count(*) FROM ecai.contenido_afirmaciones a WHERE a.contenido_id = c.id AND a.version = v.version AND cardinality(a.fragmento_ids) = 0) AS afirmaciones_sin_fuente
FROM ecai.contenidos c
JOIN LATERAL (SELECT * FROM ecai.contenido_versiones x WHERE x.contenido_id = c.id ORDER BY version DESC LIMIT 1) v ON true;

-- 5. Presupuesto de pruebas de la Etapa 3 --------------------------------------------------------------------
INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('presupuesto.etapa3_pruebas', '{"usd": 5, "desde": "2026-12-29", "workflow_prefijo": "ECAI · E3", "aprobado_por": "Gustavo"}',
  'Tope de gasto de IA para las pruebas de la Etapa 3 (además del corte mensual).'),
 ('modelos.revisor_independiente', '{"regla": "el revisor usa un modelo distinto del redactor"}', 'Independencia de la revisión automática.')
ON CONFLICT (clave) DO NOTHING;

CREATE OR REPLACE FUNCTION ecai.presupuesto_estado(p_ejecucion uuid) RETURNS jsonb LANGUAGE sql STABLE AS $$
  WITH lim AS (
    SELECT (SELECT valor::text::numeric FROM ecai.config WHERE clave = 'limite_costo_mensual_usd')   AS mensual,
           (SELECT valor::text::numeric FROM ecai.config WHERE clave = 'limite_costo_ejecucion_usd') AS por_ejecucion,
           (SELECT valor::text::numeric FROM ecai.config WHERE clave = 'alerta_costo_mensual_pct')   AS alerta,
           (SELECT (valor->>'usd')::numeric FROM ecai.config WHERE clave = 'presupuesto.etapa3_pruebas') AS e3,
           (SELECT (valor->>'desde')::date FROM ecai.config WHERE clave = 'presupuesto.etapa3_pruebas') AS e3_desde,
           (SELECT valor->>'workflow_prefijo' FROM ecai.config WHERE clave = 'presupuesto.etapa3_pruebas') AS e3_prefijo
  ), uso AS (
    SELECT COALESCE(sum(costo_usd) FILTER (WHERE creado_en >= date_trunc('month', now() AT TIME ZONE 'America/Argentina/Buenos_Aires') AT TIME ZONE 'America/Argentina/Buenos_Aires'), 0) AS mes,
           COALESCE(sum(costo_usd) FILTER (WHERE p_ejecucion IS NOT NULL AND ejecucion_id = p_ejecucion), 0) AS ejecucion,
           COALESCE(sum(costo_usd) FILTER (WHERE creado_en >= (SELECT e3_desde FROM lim) AND workflow LIKE (SELECT e3_prefijo FROM lim) || '%'), 0) AS e3
    FROM ecai.consumo_ia
  )
  SELECT jsonb_build_object(
    'gastado_mes_usd', round(uso.mes, 4), 'limite_mes_usd', lim.mensual,
    'gastado_ejecucion_usd', round(uso.ejecucion, 4), 'limite_ejecucion_usd', lim.por_ejecucion,
    'gastado_etapa3_usd', round(uso.e3, 4), 'limite_etapa3_usd', lim.e3,
    'alerta', uso.mes >= lim.mensual * lim.alerta,
    'bloqueado', uso.mes >= lim.mensual OR uso.ejecucion >= lim.por_ejecucion OR (lim.e3 IS NOT NULL AND uso.e3 >= lim.e3),
    'motivo', CASE WHEN uso.mes >= lim.mensual THEN 'limite_mensual'
                   WHEN uso.ejecucion >= lim.por_ejecucion THEN 'limite_ejecucion'
                   WHEN lim.e3 IS NOT NULL AND uso.e3 >= lim.e3 THEN 'limite_etapa3_pruebas' END)
  FROM lim, uso;
$$;

GRANT SELECT, INSERT, UPDATE ON ecai.fuente_dominios, ecai.fuentes, ecai.fuente_fragmentos, ecai.contenidos, ecai.contenido_versiones,
  ecai.contenido_afirmaciones TO ecai_rw;
GRANT SELECT ON ecai.v_contenidos, ecai.aprobadores TO ecai_rw;  -- los aprobadores solo los da de alta una persona (rol dueño)
GRANT USAGE ON ALL SEQUENCES IN SCHEMA ecai TO ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('016', 'Etapa 3 Fase A: fuentes, registro, versiones de contenido y aprobaciones')
ON CONFLICT (version) DO NOTHING;
COMMIT;
