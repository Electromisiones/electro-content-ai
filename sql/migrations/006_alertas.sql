-- Electro Content AI · Migración 006 · Control preventivo de consumo y vencimiento de credenciales
-- La key "OpenAI ECAI" tiene un tope duro de US$ 20/mes en OpenAI y vence el 2027-03-21.
-- ECAI se corta antes, a los US$ 18, y avisa a los 15 y 7 días del vencimiento.
BEGIN;
UPDATE ecai.config SET valor = '18', actualizado_en = now(),
       descripcion = 'Corte preventivo de gasto OpenAI por mes (USD). La key tiene un tope duro de 20 en OpenAI; ECAI bloquea antes.'
 WHERE clave = 'limite_costo_mensual_usd' AND valor::text::numeric <> 18;
INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('credenciales', '[{"nombre": "OpenAI ECAI", "proveedor": "openai", "vence": "2027-03-21", "avisos_dias": [15, 7]}]',
  'Credenciales con vencimiento y días de anticipación de los avisos.')
ON CONFLICT (clave) DO NOTHING;

CREATE TABLE IF NOT EXISTS ecai.alertas (
  clave      text PRIMARY KEY,                 -- evita repetir el mismo aviso
  tipo       text NOT NULL,
  asunto     text NOT NULL,
  detalle    text NOT NULL,
  creada_en  timestamptz NOT NULL DEFAULT now(),
  enviada_en timestamptz
);
GRANT SELECT, INSERT, UPDATE ON ecai.alertas TO ecai_rw;
GRANT SELECT ON ecai.alertas TO ecai_ro;

-- Calcula los avisos que corresponden hoy y los registra (una sola vez cada uno). Devuelve los que no se enviaron.
CREATE OR REPLACE FUNCTION ecai.alertas_revisar() RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE hoy date := (now() AT TIME ZONE 'America/Argentina/Buenos_Aires')::date;
        mes text := to_char(hoy, 'YYYY-MM'); p jsonb := ecai.presupuesto_estado(NULL); c jsonb; d int; a int;
BEGIN
  FOR c IN SELECT jsonb_array_elements(COALESCE((SELECT valor FROM ecai.config WHERE clave = 'credenciales'), '[]')) LOOP
    CONTINUE WHEN c->>'vence' IS NULL;
    d := (c->>'vence')::date - hoy;
    -- el aviso más cercano que ya corresponde (si faltan 5 días, el de 7)
    SELECT min(x::int) INTO a FROM jsonb_array_elements_text(c->'avisos_dias') x WHERE x::int >= d;
    IF a IS NOT NULL THEN
      INSERT INTO ecai.alertas (clave, tipo, asunto, detalle)
      VALUES ('vence:' || (c->>'nombre') || ':' || (c->>'vence') || ':' || a, 'vencimiento',
              'ECAI: la credencial ' || (c->>'nombre') || CASE WHEN d < 0 THEN ' venció' ELSE ' vence en ' || d || ' días' END,
              'La credencial ' || (c->>'nombre') || ' (' || (c->>'proveedor') || ') vence el ' || (c->>'vence') ||
              '. Crear una nueva key, cargarla en n8n y actualizar ecai.config.credenciales.')
      ON CONFLICT (clave) DO NOTHING;
    END IF;
  END LOOP;
  IF (p->>'alerta')::boolean THEN
    INSERT INTO ecai.alertas (clave, tipo, asunto, detalle)
    VALUES ('costo:' || mes || ':alerta', 'costo', 'ECAI: el gasto de OpenAI del mes llegó a US$ ' || (p->>'gastado_mes_usd'),
            'Gasto del mes US$ ' || (p->>'gastado_mes_usd') || ' de un corte preventivo de US$ ' || (p->>'limite_mes_usd') || '.')
    ON CONFLICT (clave) DO NOTHING;
  END IF;
  IF p->>'motivo' = 'limite_mensual' THEN
    INSERT INTO ecai.alertas (clave, tipo, asunto, detalle)
    VALUES ('costo:' || mes || ':bloqueo', 'costo', 'ECAI: llamadas a OpenAI bloqueadas por el corte de US$ ' || (p->>'limite_mes_usd'),
            'Gasto del mes US$ ' || (p->>'gastado_mes_usd') || '. Nuevas llamadas bloqueadas hasta el mes próximo o hasta subir ecai.config.limite_costo_mensual_usd.')
    ON CONFLICT (clave) DO NOTHING;
  END IF;
  RETURN COALESCE((SELECT jsonb_agg(jsonb_build_object('clave', clave, 'asunto', asunto, 'detalle', detalle) ORDER BY creada_en)
                   FROM ecai.alertas WHERE enviada_en IS NULL), '[]');
END $$;

CREATE OR REPLACE FUNCTION ecai.alerta_marcar_enviada(p_clave text) RETURNS void LANGUAGE sql AS $$
  UPDATE ecai.alertas SET enviada_en = now() WHERE clave = p_clave AND enviada_en IS NULL;
$$;
GRANT EXECUTE ON FUNCTION ecai.alertas_revisar(), ecai.alerta_marcar_enviada(text) TO ecai_rw;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('006', 'Corte preventivo a US$ 18 y alertas de vencimiento de credenciales')
ON CONFLICT (version) DO NOTHING;
COMMIT;
