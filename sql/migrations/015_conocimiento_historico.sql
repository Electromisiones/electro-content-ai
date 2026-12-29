-- Electro Content AI · Migración 015 · Conocimiento histórico para los agentes (2026-12-29)
-- Gustavo aprobó el informe de inteligencia histórica y cerró la Etapa 2. Pidió guardar los resultados, las hipótesis y las
-- recomendaciones como conocimiento para los futuros agentes, diferenciando hechos, correlaciones e hipótesis, y que los
-- aprendizajes históricos NO se conviertan automáticamente en reglas editoriales obligatorias.
--  1. ecai.memoria acepta naturaleza 'correlacion' y 'recomendacion' además de hecho, hipótesis y conclusión.
--  2. Nueva columna uso: 'orientativo' (por defecto) o 'regla_aprobada'. Una regla aprobada exige una persona que la confirme
--     (confirmado_por). Ningún agente puede crear reglas: memoria_proponer siempre guarda 'orientativo'.
--  3. Vista ecai.v_conocimiento_agentes: lo que las herramientas de los agentes pueden leer, con su naturaleza y universo.
--  4. Carga de los aprendizajes del informe (universo: 200 campañas enviadas; comparaciones en envíos de 5.000+ entregados).
BEGIN;

DO $m$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'memoria_naturaleza_chk') THEN
    ALTER TABLE ecai.memoria DROP CONSTRAINT memoria_naturaleza_chk;
  END IF;
  ALTER TABLE ecai.memoria ADD CONSTRAINT memoria_naturaleza_chk
    CHECK (naturaleza IN ('hecho','correlacion','hipotesis','conclusion','recomendacion'));
END $m$;

ALTER TABLE ecai.memoria ADD COLUMN IF NOT EXISTS uso text NOT NULL DEFAULT 'orientativo';
DO $u$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'memoria_uso_chk') THEN
    ALTER TABLE ecai.memoria ADD CONSTRAINT memoria_uso_chk CHECK (uso IN ('orientativo','regla_aprobada'));
    ALTER TABLE ecai.memoria ADD CONSTRAINT memoria_regla_humana_chk CHECK (uso <> 'regla_aprobada' OR confirmado_por IS NOT NULL);
  END IF;
END $u$;

-- Lo que proponen los agentes siempre es orientativo (la función de la 005 no fija uso; el valor por defecto lo garantiza).
COMMENT ON COLUMN ecai.memoria.uso IS 'orientativo: conocimiento de consulta, nunca obligatorio. regla_aprobada: solo con confirmación humana (decisión de Gustavo 2026-12-29).';

CREATE OR REPLACE VIEW ecai.v_conocimiento_agentes AS
SELECT id, tipo, clave, naturaleza, uso, estado, nivel_confianza, fuente_conocimiento, contenido,
       datos->>'universo' AS universo, datos, evidencia, valido_desde, valido_hasta, confirmado_por
FROM ecai.memoria
WHERE estado <> 'retirada' AND (valido_hasta IS NULL OR valido_hasta >= current_date);

-- Aprendizajes del informe aprobado. Hechos y correlaciones: observados y aprobados por Gustavo (estado confirmada).
-- Hipótesis y recomendaciones: quedan propuestas hasta probarse o aprobarse. Todo es orientativo.
INSERT INTO ecai.memoria (tipo, alcance, clave, contenido, datos, naturaleza, nivel_confianza, es_hipotesis, estado, origen,
                          fuente_conocimiento, uso, valido_desde, confirmado_por, confirmado_en)
SELECT v.tipo, 'permanente', v.clave, v.contenido, v.datos::jsonb, v.naturaleza, v.nivel, v.naturaleza NOT IN ('hecho','correlacion'),
       CASE WHEN v.naturaleza IN ('hecho','correlacion') THEN 'confirmada' ELSE 'propuesta' END, 'sistema',
       'campanas_propias', 'orientativo', DATE '2026-12-29',
       CASE WHEN v.naturaleza IN ('hecho','correlacion') THEN 'Gustavo (informe aprobado 2026-12-29)' END,
       CASE WHEN v.naturaleza IN ('hecho','correlacion') THEN now() END
FROM (VALUES
 ('rendimiento','hist.volumen','hecho','alta','Entre junio de 2023 y diciembre de 2026 se enviaron 200 campañas editoriales con 5.093.189 entregados, 35.217 clics únicos y 5.164 bajas.','{"universo":"200 campañas regulares y A/B enviadas; sin automatizaciones","fuente":"informe JAsUi6F3mjwfA34ZrVR243"}'),
 ('rendimiento','hist.ctr_por_anio','hecho','alta','CTR mediano por año (clic único / entregados): 2024 0,69%, 2025 0,41%, 2026 0,95% con las 200 campañas; 0,64%, 0,41% y 0,91% con los envíos de 5.000+ entregados.','{"universo":"200 enviadas y subconjunto de 180 con 5.000+ entregados","metrica":"mediana"}'),
 ('rendimiento','hist.linea_base','hecho','alta','Línea de base para comparar cambios: CTR mediano 0,59% y bajas medianas 0,071% en envíos de 5.000+ entregados.','{"universo":"180 campañas con 5.000+ entregados","metrica":"mediana"}'),
 ('editorial','hist.mezcla_objetivos','hecho','alta','189 de 200 campañas fueron de conversión, 6 educativas y ninguna de comunidad. La distribución histórica NO es objetivo editorial.','{"universo":"200 enviadas, clasificación v7"}'),
 ('editorial','hist.familias','hecho','alta','Familia principal: transversal 84, tecnología 54, climatización 18, hogar 18, iluminación 9, electricidad 6, seguridad 5, movilidad 3, herramientas 2.','{"universo":"200 enviadas, clasificación v7"}'),
 ('editorial','hist.mecanismos','hecho','alta','Cuotas sin interés aparecen en 137 de 200 campañas; 84% se envió a toda la audiencia; casi no hay emails de ciclo de vida.','{"universo":"200 enviadas"}'),
 ('rendimiento','hist.frecuencia','hecho','alta','Frecuencia irregular: 6 a 21 campañas por mes entre mayo de 2024 y marzo de 2025; 0 a 5 por mes entre abril de 2025 y octubre de 2026; 14 en noviembre de 2026.','{"universo":"200 enviadas"}'),
 ('rendimiento','corr.tamano_envio','correlacion','media','A más destinatarios, menos clics por persona (Spearman -0,38): 5.000-20.000 entregados CTR 0,98%; 40.000+ CTR 0,42%.','{"universo":"180 con 5.000+ entregados","causa_probada":false}'),
 ('rendimiento','corr.cantidad_productos','correlacion','media','A más productos listados, menos CTR (Spearman -0,41): sin productos 0,88%, 1-2 0,69%, 3-4 0,60%, 5-6 0,47%.','{"universo":"180 con 5.000+ entregados","causa_probada":false}'),
 ('rendimiento','corr.ctr_bajas','correlacion','media','Las campañas con más clics también tienen más bajas (Spearman +0,65).','{"universo":"180 con 5.000+ entregados","causa_probada":false}'),
 ('rendimiento','corr.apertura_ctr','correlacion','media','La apertura casi no predice los clics (Spearman +0,08); confirma usar clics y bajas como indicadores.','{"universo":"180 con 5.000+ entregados"}'),
 ('rendimiento','corr.fechas','correlacion','baja','Índice de clics frente a la mediana del año: Black Friday 2,14, Hot Sale 1,56, vuelta a clases 0,76, Navidad 0,84.','{"universo":"180 con 5.000+ entregados","n_minimo":9,"causa_probada":false}'),
 ('rendimiento','corr.educacion_eventos','correlacion','baja','Las campañas educativas o de capacitación (5 comparables) tuvieron índice de clics 1,11 y bajas 0,93 frente a su año. Muestra chica.','{"universo":"180 con 5.000+ entregados","n":5,"causa_probada":false}'),
 ('rendimiento','corr.anuncio_simple','correlacion','baja','Los anuncios sin grilla de productos tuvieron índice de clics 1,45 pero bajas 2,61 frente a su año.','{"universo":"180 con 5.000+ entregados","n":20,"causa_probada":false}'),
 ('rendimiento','corr.horario','correlacion','baja','Los envíos entre las 13 y las 16 h tuvieron índice de clics 1,36 a 1,40 frente a 0,81 a 0,95 a la mañana.','{"universo":"180 con 5.000+ entregados","causa_probada":false}'),
 ('estrategica','hip.h1_educacion','hipotesis','media','Un contenido educativo sobre electricidad genera más clics por persona que un catálogo con cuotas, sin más bajas.','{"prueba":"A/B en un segmento","metrica":"CTR y bajas"}'),
 ('editorial','hip.h2_un_foco','hipotesis','media','Un email con un solo foco (1 tema, 1 a 3 productos) rinde más que una grilla de 5 o 6 productos.','{"prueba":"A/B mismo tema","metrica":"CTR"}'),
 ('audiencia','hip.h3_segmento_interes','hipotesis','media','Segmentar por interés (electricidad, climatización, tecnología) sube clics y baja bajas.','{"prueba":"segmento por clics previos contra grupo al azar","metrica":"CTR y bajas"}'),
 ('rendimiento','hip.h4_frecuencia','hipotesis','baja','La frecuencia irregular aumenta las bajas.','{"prueba":"calendario estable 8 semanas","metrica":"bajas y quejas"}'),
 ('rendimiento','hip.h5_horario','hipotesis','baja','Enviar entre las 13 y las 16 h da más clics que a la mañana.','{"prueba":"mismo email a dos horarios","metrica":"CTR"}'),
 ('audiencia','hip.h6_marca_profesional','hipotesis','baja','Mencionar asesoramiento y sucursales mejora la respuesta de quienes muestran afinidad profesional.','{"prueba":"A/B de bloque de marca","metrica":"CTR por segmento"}'),
 ('rendimiento','hip.h7_anuncios','hipotesis','baja','Los anuncios sin productos generan clics por curiosidad pero cansan a la lista.','{"prueba":"limitar frecuencia y medir bajas a 30 días","metrica":"bajas"}'),
 ('estrategica','rec.linea_base','recomendacion','alta','Usar el historial como línea de base y no como objetivo; mantener la mezcla 50/20/30 como hipótesis configurable.','{"aprobacion":"cualquier regla editorial requiere aprobación humana"}'),
 ('estrategica','rec.experimentos','recomendacion','media','Empezar por H1, H2 y H3 con criterios estadísticos definidos antes del envío y control de clics automatizados.','{}'),
 ('estrategica','rec.texto_real','recomendacion','media','Escribir los emails con texto real y no solo imágenes, para entrega, accesibilidad y medición.','{}'),
 ('audiencia','obs.profesion_vs_afinidad','conclusion','alta','Profesión confirmada (declarada por la persona o registrada en el CRM) y afinidad temática inferida (clics o compras en electricidad) son datos distintos y se guardan por separado; una línea de producto profesional no implica destinatario profesional.','{"origen":"observación de Gustavo 2026-12-29"}'),
 ('rendimiento','obs.automatizaciones','conclusion','alta','El informe histórico analiza solo campañas editoriales (regulares y A/B). Las automatizaciones se analizan aparte con sus propios reportes; los emails de bienvenida o reconfirmación enviados como campañas se marcan como ciclo de vida.','{"origen":"observación de Gustavo 2026-12-29"}'),
 ('rendimiento','obs.clics_automatizados','conclusion','alta','Los clics pueden incluir clics automáticos de filtros de seguridad; los envíos chicos (menos de 5.000) muestran tasas atípicas y no se usan para comparar.','{"origen":"observación de Gustavo 2026-12-29"}')
) AS v(tipo, clave, naturaleza, nivel, contenido, datos)
ON CONFLICT (tipo, clave) WHERE estado <> 'retirada' DO NOTHING;

INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('conocimiento.reglas', '{"aprobado_por":"Gustavo","aprobado_en":"2026-12-29","regla":"los aprendizajes históricos son orientativos; ninguno se convierte en regla editorial obligatoria sin aprobación humana"}',
  'Uso del conocimiento histórico por los agentes.'),
 ('validacion.revision_humana', '{"estado":"pendiente","campanas":10,"pedido":"2026-12-29","nota":"revisión humana de 10 campañas para complementar la revisión ciega de Claude (97%)"}',
  'Revisión humana pendiente de la clasificación.')
ON CONFLICT (clave) DO NOTHING;

GRANT SELECT ON ecai.v_conocimiento_agentes TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('015', 'Cierre Etapa 2: conocimiento histórico orientativo para los agentes')
ON CONFLICT (version) DO NOTHING;
COMMIT;
