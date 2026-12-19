-- Electro Content AI · Migración 003
-- 1. La familia gpt-6 rechaza temperature distinta de la por defecto: se deja NULL y WF00 no la envía.
-- 2. Corrige el prompt de prueba: el nodo Postgres de n8n resuelve llaves dobles dentro del texto de la consulta
--    (aunque no empiece con "="), así que la v1 cargada por n8n quedó con "undefined". Se publica la v2
--    construyendo las llaves con chr() para que la migración funcione tanto en psql como en n8n.
BEGIN;
UPDATE ecai.modelos SET temperatura = NULL, notas = notas || ' · La familia gpt-6 solo acepta la temperatura por defecto', actualizado_en = now()
 WHERE temperatura IS NOT NULL;
SELECT ecai.prompt_publicar('sistema.prueba_humo', 'clasificador',
  'Sos un componente de prueba de Electro Content AI. Respondé solo con JSON válido.',
  'Devolvé {"ok": true, "eco": "' || repeat(chr(123), 2) || 'texto' || repeat(chr(125), 2) || '"}',
  '["texto"]', 'Corrige v1: al cargarla por n8n la variable se reemplazó por undefined')
 WHERE NOT EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'sistema.prueba_humo' AND version >= 2);
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('003', 'Modelos sin temperatura; prompt de prueba v2') ON CONFLICT (version) DO NOTHING;
COMMIT;
