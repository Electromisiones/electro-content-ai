-- Electro Content AI · Migración 001 · Schema base (Etapa 1)
-- Crea el schema independiente `ecai` en Neon. No modifica tablas existentes.
-- Idempotente: puede ejecutarse más de una vez.

BEGIN;

CREATE SCHEMA IF NOT EXISTS ecai;
COMMENT ON SCHEMA ecai IS 'Electro Content AI: configuración, registro, costos, prompts, memoria y datos de Mailchimp';

-- Roles de grupo sin login (menor privilegio). Los usuarios con login se crean desde la consola de Neon
-- y se agregan a estos grupos: ecai_rw para los workflows deterministas, ecai_ro para las herramientas de agentes.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ecai_rw') THEN CREATE ROLE ecai_rw NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ecai_ro') THEN CREATE ROLE ecai_ro NOLOGIN; END IF;
END $$;

CREATE TABLE IF NOT EXISTS ecai.schema_migrations (
  version     text PRIMARY KEY,
  descripcion text NOT NULL,
  aplicada_en timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------- Configuración centralizada
CREATE TABLE IF NOT EXISTS ecai.config (
  clave          text PRIMARY KEY,
  valor          jsonb NOT NULL,
  descripcion    text NOT NULL,
  actualizado_en timestamptz NOT NULL DEFAULT now(),
  actualizado_por text NOT NULL DEFAULT current_user
);

CREATE TABLE IF NOT EXISTS ecai.modelos (
  rol               text PRIMARY KEY,           -- investigador, redactor, revisor, planificador, analista, clasificador
  proveedor         text NOT NULL DEFAULT 'openai',
  modelo            text NOT NULL,
  temperatura       numeric(3,2),
  max_tokens_salida integer NOT NULL DEFAULT 2000 CHECK (max_tokens_salida > 0),
  precio_input_1m   numeric(10,4) NOT NULL,      -- USD por millón de tokens
  precio_cached_1m  numeric(10,4) NOT NULL,
  precio_output_1m  numeric(10,4) NOT NULL,
  activo            boolean NOT NULL DEFAULT true,
  notas             text,
  actualizado_en    timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------- Prompts versionados
CREATE TABLE IF NOT EXISTS ecai.prompts (
  id          bigserial PRIMARY KEY,
  clave       text NOT NULL,
  version     integer NOT NULL CHECK (version > 0),
  rol_modelo  text REFERENCES ecai.modelos(rol),
  sistema     text NOT NULL,
  plantilla   text NOT NULL DEFAULT '',          -- variables como {{nombre}}
  variables   jsonb NOT NULL DEFAULT '[]',
  estado      text NOT NULL DEFAULT 'borrador' CHECK (estado IN ('borrador','activo','retirado')),
  hash        text GENERATED ALWAYS AS (md5(sistema || E'\n---\n' || plantilla)) STORED,
  notas       text,
  creado_por  text NOT NULL DEFAULT current_user,
  creado_en   timestamptz NOT NULL DEFAULT now(),
  UNIQUE (clave, version)
);
CREATE UNIQUE INDEX IF NOT EXISTS prompts_un_activo ON ecai.prompts (clave) WHERE estado = 'activo';

-- ---------------------------------------------------------------- Registro de ejecuciones, errores y costos
CREATE TABLE IF NOT EXISTS ecai.ejecuciones (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workflow         text NOT NULL,
  n8n_execution_id text,
  idempotency_key  text UNIQUE,
  modo_prueba      boolean NOT NULL,
  estado           text NOT NULL DEFAULT 'en_curso' CHECK (estado IN ('en_curso','ok','error','omitida','cancelada')),
  parametros       jsonb NOT NULL DEFAULT '{}',
  resumen          jsonb,
  iniciada_en      timestamptz NOT NULL DEFAULT now(),
  finalizada_en    timestamptz
);
CREATE INDEX IF NOT EXISTS ejecuciones_wf_fecha ON ecai.ejecuciones (workflow, iniciada_en DESC);

CREATE TABLE IF NOT EXISTS ecai.errores (
  id               bigserial PRIMARY KEY,
  ejecucion_id     uuid REFERENCES ecai.ejecuciones(id),
  workflow         text NOT NULL,
  n8n_execution_id text,
  nodo             text,
  mensaje          text NOT NULL,
  detalle          jsonb NOT NULL DEFAULT '{}',
  creado_en        timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ecai.consumo_ia (
  id              bigserial PRIMARY KEY,
  ejecucion_id    uuid REFERENCES ecai.ejecuciones(id),
  workflow        text NOT NULL,
  componente      text NOT NULL,
  rol_modelo      text,
  modelo          text NOT NULL,
  prompt_clave    text,
  prompt_version  integer,
  tokens_input    integer NOT NULL DEFAULT 0,
  tokens_cached   integer NOT NULL DEFAULT 0,
  tokens_output   integer NOT NULL DEFAULT 0,
  costo_usd       numeric(12,6) NOT NULL DEFAULT 0,
  modo_prueba     boolean NOT NULL DEFAULT true,
  creado_en       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS consumo_fecha ON ecai.consumo_ia (creado_en);

CREATE TABLE IF NOT EXISTS ecai.herramientas_log (
  id             bigserial PRIMARY KEY,
  ejecucion_id   uuid REFERENCES ecai.ejecuciones(id),
  herramienta    text NOT NULL,
  agente         text,
  parametros     jsonb NOT NULL DEFAULT '{}',
  ok             boolean NOT NULL,
  resultados     integer,
  fuentes        jsonb NOT NULL DEFAULT '[]',
  error          text,
  duracion_ms    integer,
  creado_en      timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------- Memoria persistente (WF02, estructura inicial)
CREATE TABLE IF NOT EXISTS ecai.memoria (
  id             bigserial PRIMARY KEY,
  tipo           text NOT NULL CHECK (tipo IN ('rendimiento','audiencia','editorial','estrategica')),
  alcance        text NOT NULL DEFAULT 'permanente' CHECK (alcance IN ('puntual','temporal','permanente')),
  clave          text NOT NULL,
  contenido      text NOT NULL,
  datos          jsonb NOT NULL DEFAULT '{}',
  evidencia      jsonb NOT NULL DEFAULT '[]',
  confianza      numeric(3,2) CHECK (confianza BETWEEN 0 AND 1),
  es_hipotesis   boolean NOT NULL DEFAULT true,     -- hipótesis vs causa demostrada
  estado         text NOT NULL DEFAULT 'propuesta' CHECK (estado IN ('propuesta','confirmada','retirada')),
  origen         text NOT NULL CHECK (origen IN ('humano','agente','sistema')),
  ejecucion_id   uuid REFERENCES ecai.ejecuciones(id),
  valido_desde   date,
  valido_hasta   date,
  confirmado_por text,
  confirmado_en  timestamptz,
  creado_en      timestamptz NOT NULL DEFAULT now(),
  CHECK (estado <> 'confirmada' OR confirmado_por IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS memoria_tipo_estado ON ecai.memoria (tipo, estado);

CREATE TABLE IF NOT EXISTS ecai.aprobaciones (
  id             bigserial PRIMARY KEY,
  objeto_tipo    text NOT NULL,                     -- calendario, pieza, campana, memoria
  objeto_id      text NOT NULL,
  hash_contenido text NOT NULL,
  hash_audiencia text,
  decision       text NOT NULL CHECK (decision IN ('aprobado','rechazado','cambios')),
  comentario     text,
  decidido_por   text NOT NULL,
  decidido_en    timestamptz NOT NULL DEFAULT now(),
  invalidada_en  timestamptz
);

-- ---------------------------------------------------------------- Mailchimp (WF01, solo lectura)
CREATE TABLE IF NOT EXISTS ecai.mc_audiencias (
  id          text PRIMARY KEY,
  nombre      text,
  stats       jsonb,
  datos       jsonb,
  capturado_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ecai.mc_estructura (            -- grupos, segmentos, etiquetas, campos
  audiencia_id text NOT NULL,
  tipo         text NOT NULL CHECK (tipo IN ('grupo','interes','segmento','etiqueta','campo')),
  id           text NOT NULL,
  nombre       text,
  miembros     integer,
  datos        jsonb,
  capturado_en timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (audiencia_id, tipo, id)
);

CREATE TABLE IF NOT EXISTS ecai.mc_tiendas (
  id           text PRIMARY KEY,
  audiencia_id text,
  nombre       text,
  moneda       text,
  plataforma   text,
  datos        jsonb,
  capturado_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ecai.mc_campanas (
  id           text PRIMARY KEY,
  web_id       bigint,
  tipo         text,
  estado       text,
  audiencia_id text,
  segmento     jsonb,
  asunto       text,
  preheader    text,
  titulo       text,
  enviada_en   timestamptz,
  destinatarios integer,
  datos        jsonb,
  capturado_en timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS ecai.mc_metricas (
  campana_id     text NOT NULL REFERENCES ecai.mc_campanas(id),
  capturado_en   timestamptz NOT NULL DEFAULT now(),
  enviados       integer,
  entregados     integer,
  rebotes_duros  integer,
  rebotes_blandos integer,
  aperturas_unicas integer,
  tasa_apertura  numeric(8,6),
  clics_unicos   integer,
  tasa_clic      numeric(8,6),
  bajas          integer,
  quejas         integer,
  pedidos        integer,
  ingresos       numeric(14,2),
  moneda         text,
  datos          jsonb,
  PRIMARY KEY (campana_id, capturado_en)
);

CREATE TABLE IF NOT EXISTS ecai.mc_auditorias (
  id            bigserial PRIMARY KEY,
  ejecucion_id  uuid REFERENCES ecai.ejecuciones(id),
  resumen       jsonb NOT NULL,
  hallazgos     jsonb NOT NULL DEFAULT '[]',
  creado_en     timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------- Permisos
GRANT USAGE ON SCHEMA ecai TO ecai_rw, ecai_ro;
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA ecai TO ecai_rw;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA ecai TO ecai_rw;
GRANT SELECT ON ecai.config, ecai.modelos, ecai.prompts, ecai.memoria, ecai.mc_audiencias, ecai.mc_estructura,
               ecai.mc_tiendas, ecai.mc_campanas, ecai.mc_metricas, ecai.mc_auditorias TO ecai_ro;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('001', 'Schema base: config, modelos, prompts, registro, costos, memoria, Mailchimp')
ON CONFLICT (version) DO NOTHING;

COMMIT;
