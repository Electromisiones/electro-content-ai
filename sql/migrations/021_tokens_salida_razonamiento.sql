-- Electro Content AI · Migración 021 · Más tokens de salida para redactor y revisores (2026-12-30)
-- La primera corrida de la versión 2 se cortó: en la ronda de corrección el redactor gastó sus 4000 tokens de salida
-- en razonamiento interno (finish_reason = length) y no llegó a escribir el JSON. El contenido v2 (email + artículo +
-- recursos visuales) necesita más margen. El costo queda acotado por correccion.limites (US$ 0,40 por contenido)
-- y por el tope de la Etapa 3. Sin cambio de modelo.
BEGIN;
UPDATE ecai.modelos SET max_tokens_salida = 12000, actualizado_en = now() WHERE rol = 'redactor' AND max_tokens_salida < 12000;
UPDATE ecai.modelos SET max_tokens_salida = 8000, actualizado_en = now() WHERE rol IN ('revisor_independiente', 'investigador') AND max_tokens_salida < 8000;
-- Cierra como error la ejecución que quedó abierta por el corte.
UPDATE ecai.ejecuciones SET estado = 'error', finalizada_en = now(),
       resumen = COALESCE(resumen, '{}') || '{"motivo": "redactor sin tokens de salida (finish_reason length) en la ronda de corrección"}'
 WHERE workflow = 'ECAI · E3 · Contenidos v2 con corrección' AND estado = 'en_curso';
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('021', 'Etapa 3: más tokens de salida para redactor y revisores')
ON CONFLICT (version) DO NOTHING;
COMMIT;
