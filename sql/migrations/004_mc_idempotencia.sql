-- Electro Content AI · Migración 004 · Ejecuciones repetidas sin duplicados y sincronización de la tienda
-- 1. ecai.mc_metricas guarda una foto por campaña y por día: repetir WF01 el mismo día actualiza en lugar de insertar.
-- 2. ecai.mc_tiendas.sincronizacion guarda qué datos de PrestaShop llegan a Mailchimp (conteos y fechas, sin datos personales).
BEGIN;
ALTER TABLE ecai.mc_metricas ADD COLUMN IF NOT EXISTS dia date;
UPDATE ecai.mc_metricas SET dia = (capturado_en AT TIME ZONE 'America/Argentina/Buenos_Aires')::date WHERE dia IS NULL;
DELETE FROM ecai.mc_metricas m USING ecai.mc_metricas n
 WHERE m.campana_id = n.campana_id AND m.dia = n.dia AND m.capturado_en < n.capturado_en;
ALTER TABLE ecai.mc_metricas ALTER COLUMN dia SET DEFAULT ((now() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date);
ALTER TABLE ecai.mc_metricas ALTER COLUMN dia SET NOT NULL;
DO $m$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mc_metricas_pkey' AND pg_get_constraintdef(oid) LIKE '%capturado_en%') THEN
    ALTER TABLE ecai.mc_metricas DROP CONSTRAINT mc_metricas_pkey;
    ALTER TABLE ecai.mc_metricas ADD CONSTRAINT mc_metricas_pkey PRIMARY KEY (campana_id, dia);
  END IF;
END $m$;
ALTER TABLE ecai.mc_tiendas ADD COLUMN IF NOT EXISTS sincronizacion jsonb;
CREATE OR REPLACE FUNCTION ecai.mc_guardar_auditoria(p_ejecucion uuid, p jsonb) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE n_aud int; n_est int; n_tie int; n_cam int; n_met int;
BEGIN
  INSERT INTO ecai.mc_audiencias (id, nombre, stats, datos, capturado_en)
  SELECT a->>'id', a->>'name', a->'stats', a, now() FROM jsonb_array_elements(COALESCE(p->'audiencias', '[]')) a
  ON CONFLICT (id) DO UPDATE SET nombre = EXCLUDED.nombre, stats = EXCLUDED.stats, datos = EXCLUDED.datos, capturado_en = now();
  GET DIAGNOSTICS n_aud = ROW_COUNT;

  INSERT INTO ecai.mc_estructura (audiencia_id, tipo, id, nombre, miembros, datos, capturado_en)
  SELECT e->>'audiencia_id', e->>'tipo', e->>'id', e->>'nombre', (e->>'miembros')::int, e->'datos', now()
  FROM jsonb_array_elements(COALESCE(p->'estructura', '[]')) e
  ON CONFLICT (audiencia_id, tipo, id) DO UPDATE SET nombre = EXCLUDED.nombre, miembros = EXCLUDED.miembros,
    datos = EXCLUDED.datos, capturado_en = now();
  GET DIAGNOSTICS n_est = ROW_COUNT;

  INSERT INTO ecai.mc_tiendas (id, audiencia_id, nombre, moneda, plataforma, datos, sincronizacion, capturado_en)
  SELECT s->>'id', s->>'list_id', s->>'name', s->>'currency_code', s->>'platform', s - 'sincronizacion', s->'sincronizacion', now()
  FROM jsonb_array_elements(COALESCE(p->'tiendas', '[]')) s
  ON CONFLICT (id) DO UPDATE SET nombre = EXCLUDED.nombre, moneda = EXCLUDED.moneda, plataforma = EXCLUDED.plataforma,
    datos = EXCLUDED.datos, sincronizacion = EXCLUDED.sincronizacion, capturado_en = now();
  GET DIAGNOSTICS n_tie = ROW_COUNT;

  INSERT INTO ecai.mc_campanas (id, web_id, tipo, estado, audiencia_id, segmento, asunto, preheader, titulo, enviada_en, destinatarios, datos, capturado_en)
  SELECT c->>'id', (c->>'web_id')::bigint, c->>'type', c->>'status', c->'recipients'->>'list_id', c->'recipients'->'segment_opts',
         c->'settings'->>'subject_line', c->'settings'->>'preview_text', c->'settings'->>'title',
         NULLIF(c->>'send_time', '')::timestamptz, (c->>'emails_sent')::int, c, now()
  FROM jsonb_array_elements(COALESCE(p->'campanas', '[]')) c
  ON CONFLICT (id) DO UPDATE SET estado = EXCLUDED.estado, segmento = EXCLUDED.segmento, asunto = EXCLUDED.asunto,
    preheader = EXCLUDED.preheader, titulo = EXCLUDED.titulo, enviada_en = EXCLUDED.enviada_en,
    destinatarios = EXCLUDED.destinatarios, datos = EXCLUDED.datos, capturado_en = now();
  GET DIAGNOSTICS n_cam = ROW_COUNT;

  INSERT INTO ecai.mc_metricas (campana_id, enviados, entregados, rebotes_duros, rebotes_blandos, aperturas_unicas, tasa_apertura,
                                clics_unicos, tasa_clic, bajas, quejas, pedidos, ingresos, moneda, datos)
  SELECT r->>'id', (r->>'emails_sent')::int,
         (r->>'emails_sent')::int - COALESCE((r->'bounces'->>'hard_bounces')::int, 0) - COALESCE((r->'bounces'->>'soft_bounces')::int, 0),
         (r->'bounces'->>'hard_bounces')::int, (r->'bounces'->>'soft_bounces')::int,
         (r->'opens'->>'unique_opens')::int, (r->'opens'->>'open_rate')::numeric,
         (r->'clicks'->>'unique_subscriber_clicks')::int, (r->'clicks'->>'click_rate')::numeric,
         (r->>'unsubscribed')::int, (r->>'abuse_reports')::int,
         (r->'ecommerce'->>'total_orders')::int, (r->'ecommerce'->>'total_revenue')::numeric, r->'ecommerce'->>'currency_code', r
  FROM jsonb_array_elements(COALESCE(p->'reportes', '[]')) r
  WHERE EXISTS (SELECT 1 FROM ecai.mc_campanas c WHERE c.id = r->>'id')
  ON CONFLICT (campana_id, dia) DO UPDATE SET enviados = EXCLUDED.enviados, entregados = EXCLUDED.entregados,
    rebotes_duros = EXCLUDED.rebotes_duros, rebotes_blandos = EXCLUDED.rebotes_blandos, aperturas_unicas = EXCLUDED.aperturas_unicas,
    tasa_apertura = EXCLUDED.tasa_apertura, clics_unicos = EXCLUDED.clics_unicos, tasa_clic = EXCLUDED.tasa_clic, bajas = EXCLUDED.bajas,
    quejas = EXCLUDED.quejas, pedidos = EXCLUDED.pedidos, ingresos = EXCLUDED.ingresos, moneda = EXCLUDED.moneda, datos = EXCLUDED.datos,
    capturado_en = now();
  GET DIAGNOSTICS n_met = ROW_COUNT;

  INSERT INTO ecai.mc_auditorias (ejecucion_id, resumen, hallazgos)
  VALUES (p_ejecucion, COALESCE(p->'resumen', '{}'), COALESCE(p->'hallazgos', '[]'));

  RETURN jsonb_build_object('audiencias', n_aud, 'estructura', n_est, 'tiendas', n_tie, 'campanas', n_cam, 'metricas', n_met);
END $$;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('004', 'Métricas por campaña y día (idempotente); sincronización de tienda')
ON CONFLICT (version) DO NOTHING;
COMMIT;
