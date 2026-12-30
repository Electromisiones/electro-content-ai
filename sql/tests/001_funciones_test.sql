-- Pruebas de las funciones de ecai. Corren dentro de una transacción que se revierte: no dejan datos.
-- Nota: no usar llaves dobles en este archivo; el nodo Postgres de n8n las resuelve como expresiones.
-- Uso: psql -v ON_ERROR_STOP=1 -f sql/tests/001_funciones_test.sql   → imprime PASS por prueba o aborta.
BEGIN;
-- Copia de productos mínima para la prueba 28 (en Neon ya existe public.productos; acá se crea y se revierte).
CREATE TABLE IF NOT EXISTS public.productos (rubro varchar(50), linea varchar(100), codigo_articulo integer, nombre_producto varchar(255), marca varchar(50), modelo varchar(100), proveedor integer, codigo_proveedor varchar(100));
INSERT INTO public.productos VALUES ('Protecciones', 'Termomagnéticas', 1001, 'Interruptor termomagnético 2x16 A curva C', 'Marca', 'M1', 1, 'X');

DO $$
DECLARE r jsonb; e uuid; e2 jsonb; c jsonb; p jsonb; n int; vmax int;
BEGIN
  -- 1. Modo de prueba activo por defecto
  ASSERT ecai.modo_prueba() = true, 'modo_prueba debe arrancar en true';
  RAISE NOTICE 'PASS 1 modo_prueba por defecto';

  -- 2. Config centralizada trae modelos y presupuesto
  c := ecai.config_obtener();
  ASSERT c->'modelos'->'investigador'->>'modelo' IS NOT NULL, 'falta modelo investigador';
  ASSERT (c->'presupuesto'->>'bloqueado')::boolean = false, 'presupuesto no debería estar bloqueado';
  RAISE NOTICE 'PASS 2 config_obtener';

  -- 3. Idempotencia de ejecuciones
  r := ecai.ejecucion_iniciar('TEST', 'x1', '{"a":1}', 'test-idem-1');
  e := (r->>'ejecucion_id')::uuid;
  e2 := ecai.ejecucion_iniciar('TEST', 'x2', '{"a":1}', 'test-idem-1');
  ASSERT (e2->>'duplicada')::boolean AND (e2->>'ejecucion_id')::uuid = e, 'la segunda ejecución debe detectarse como duplicada';
  RAISE NOTICE 'PASS 3 idempotencia';

  -- 4. Costo calculado con precios de la tabla (clasificador: 0.10 / 0.01 / 0.50 por 1M)
  r := ecai.registrar_consumo(e, 'TEST', 'prueba', 'clasificador', 'gpt-6-luna',
        '{"prompt_tokens":1000000,"completion_tokens":1000000,"prompt_tokens_details":{"cached_tokens":500000}}');
  ASSERT (r->>'costo_usd')::numeric = 0.555, format('costo esperado 0.555, obtenido %s', r->>'costo_usd');
  RAISE NOTICE 'PASS 4 costo con tokens cacheados';

  -- 5. Límite por ejecución bloquea
  UPDATE ecai.config SET valor = '0.5' WHERE clave = 'limite_costo_ejecucion_usd';
  r := ecai.presupuesto_estado(e);
  ASSERT (r->>'bloqueado')::boolean AND r->>'motivo' = 'limite_ejecucion', 'debe bloquear por límite de ejecución';
  RAISE NOTICE 'PASS 5 límite por ejecución';

  -- 6. Límite mensual bloquea
  UPDATE ecai.config SET valor = '100' WHERE clave = 'limite_costo_ejecucion_usd';
  UPDATE ecai.config SET valor = '0.5' WHERE clave = 'limite_costo_mensual_usd';
  r := ecai.presupuesto_estado(NULL);
  ASSERT (r->>'bloqueado')::boolean AND r->>'motivo' = 'limite_mensual', 'debe bloquear por límite mensual';
  RAISE NOTICE 'PASS 6 límite mensual';

  -- 7. Error marca la ejecución
  r := ecai.registrar_error('TEST', 'x1', 'Nodo', 'falla simulada', '{}');
  ASSERT (SELECT estado FROM ecai.ejecuciones WHERE id = e) = 'error', 'la ejecución debe quedar en error';
  RAISE NOTICE 'PASS 7 registrar_error';

  -- 8. Finalizar dos veces falla
  BEGIN
    PERFORM ecai.ejecucion_finalizar(e, 'ok', '{}');
    RAISE EXCEPTION 'debió fallar';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM = 'debió fallar' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS 8 no se finaliza una ejecución cerrada';

  -- 9. Versionado de prompts: publicar retira la versión anterior
  SELECT max(version) INTO vmax FROM ecai.prompts WHERE clave = 'sistema.prueba_humo';
  p := ecai.prompt_publicar('sistema.prueba_humo', 'clasificador', 'v2 sistema', 'v2 texto', '["texto"]', 'test');
  ASSERT (p->>'version')::int = vmax + 1, 'debe crear una versión nueva';
  ASSERT (SELECT estado FROM ecai.prompts WHERE clave = 'sistema.prueba_humo' AND version = vmax) = 'retirado', 'la versión anterior debe quedar retirada';
  ASSERT ecai.prompt_obtener('sistema.prueba_humo', vmax)->>'sistema' <> 'v2 sistema', 'la versión anterior debe seguir disponible';
  RAISE NOTICE 'PASS 9 versionado de prompts';

  -- 10. Memoria permanente confirmada exige quién confirmó
  BEGIN
    INSERT INTO ecai.memoria (tipo, clave, contenido, estado, origen) VALUES ('editorial', 'tono', 'x', 'confirmada', 'humano');
    RAISE EXCEPTION 'debió fallar';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  RAISE NOTICE 'PASS 10 memoria confirmada requiere confirmado_por';

  -- 11. Guardado de auditoría Mailchimp
  r := ecai.mc_guardar_auditoria(e, '{
    "audiencias":[{"id":"L1","name":"Lista","stats":{"member_count":10}}],
    "estructura":[{"audiencia_id":"L1","tipo":"etiqueta","id":"9","nombre":"Afinidad: Hogar","miembros":3}],
    "tiendas":[{"id":"S1","list_id":"L1","name":"Tienda","currency_code":"ARS","platform":"PrestaShop"}],
    "campanas":[{"id":"C1","web_id":1,"type":"regular","status":"sent","recipients":{"list_id":"L1"},"settings":{"subject_line":"Hola"},"send_time":"2026-01-01T10:00:00Z","emails_sent":10}],
    "reportes":[{"id":"C1","emails_sent":10,"bounces":{"hard_bounces":1,"soft_bounces":0},"opens":{"unique_opens":4,"open_rate":0.4},"clicks":{"unique_subscriber_clicks":2,"click_rate":0.2},"unsubscribed":0,"abuse_reports":0,"ecommerce":{"total_orders":1,"total_revenue":1000,"currency_code":"ARS"}},
                 {"id":"HUERFANA","emails_sent":1}],
    "resumen":{"ok":true},"hallazgos":[]}');
  ASSERT (r->>'campanas')::int = 1 AND (r->>'metricas')::int = 1, format('guardado inesperado: %s', r);
  ASSERT (SELECT entregados FROM ecai.mc_metricas WHERE campana_id = 'C1') = 9, 'entregados = enviados - rebotes';
  RAISE NOTICE 'PASS 11 mc_guardar_auditoria (ignora reportes sin campaña)';

  -- 12. Re-guardar es idempotente para campañas
  r := ecai.mc_guardar_auditoria(e, '{"campanas":[{"id":"C1","status":"sent","settings":{"subject_line":"Hola 2"}}]}');
  SELECT count(*) INTO n FROM ecai.mc_campanas WHERE id = 'C1';
  ASSERT n = 1 AND (SELECT asunto FROM ecai.mc_campanas WHERE id = 'C1') = 'Hola 2', 'upsert de campañas';
  RAISE NOTICE 'PASS 12 upsert idempotente';
  -- 13. Repetir la auditoría el mismo día no duplica métricas y guarda la sincronización de la tienda
  r := ecai.mc_guardar_auditoria(e, '{"tiendas":[{"id":"S1","list_id":"L1","currency_code":"ARS","sincronizacion":{"productos":5}}],"reportes":[{"id":"C1","emails_sent":10,"opens":{"unique_opens":5}}]}');
  r := ecai.mc_guardar_auditoria(e, '{"reportes":[{"id":"C1","emails_sent":10,"opens":{"unique_opens":6}}]}');
  SELECT count(*) INTO n FROM ecai.mc_metricas WHERE campana_id = 'C1';
  ASSERT n = 1, format('esperaba 1 fila de métricas por día, hay %s', n);
  ASSERT (SELECT aperturas_unicas FROM ecai.mc_metricas WHERE campana_id = 'C1') = 6, 'la segunda corrida debe actualizar';
  ASSERT (SELECT sincronizacion->>'productos' FROM ecai.mc_tiendas WHERE id = 'S1') = '5', 'sincronización de tienda';
  RAISE NOTICE 'PASS 13 métricas idempotentes por día';
  -- 14. Clasificación y memoria de aprendizajes (Etapa 2)
  ASSERT jsonb_array_length(ecai.mc_campanas_sin_clasificar(999, 10)) >= 1, 'debe listar campañas sin clasificar';
  r := ecai.mc_guardar_clasificacion(e, 'C1', 999, 'gpt-6-luna', '{"ocasion":"navidad","tematica":"regalos hogar","categorias_producto":["electrodomesticos_hogar"],"publico":"general","tipo_contenido":"promocion_descuento","objetivo_comercial":"venta_directa","formato":"catalogo_multiproducto","senales_asunto":{"emoji":true},"confianza":0.8}');
  r := ecai.mc_guardar_clasificacion(e, 'C1', 999, 'gpt-6-luna', '{"ocasion":"navidad","tematica":"regalos","categorias_producto":[],"confianza":1.7}');
  SELECT count(*) INTO n FROM ecai.mc_clasificacion WHERE campana_id = 'C1' AND prompt_version = 999;
  ASSERT n = 1 AND (SELECT confianza FROM ecai.mc_clasificacion WHERE campana_id = 'C1' AND prompt_version = 999) = 1, 'clasificación idempotente y confianza acotada';
  ASSERT jsonb_array_length(ecai.mc_campanas_sin_clasificar(999, 100000)) = (SELECT count(*) FROM ecai.v_campanas_rendimiento WHERE id <> 'C1'), 'C1 ya no figura pendiente';
  ASSERT (SELECT tematica FROM ecai.v_campanas_rendimiento WHERE id = 'C1') = 'regalos', 'la vista toma la última clasificación';
  PERFORM ecai.memoria_proponer(e, '{"tipo":"rendimiento","clave":"test.clic","contenido":"v1","naturaleza":"hecho","nivel_confianza":"alta","confianza":0.9}');
  PERFORM ecai.memoria_proponer(e, '{"tipo":"rendimiento","clave":"test.clic","contenido":"v2","naturaleza":"hipotesis","nivel_confianza":"baja","confianza":0.3}');
  ASSERT (SELECT count(*) FROM ecai.memoria WHERE clave = 'test.clic' AND estado = 'propuesta') = 1, 'una sola propuesta vigente por clave';
  ASSERT (SELECT contenido FROM ecai.memoria WHERE clave = 'test.clic' AND estado = 'propuesta') = 'v2', 'la nueva reemplaza a la anterior';
  RAISE NOTICE 'PASS 14 clasificación y memoria de aprendizajes';
  -- 15. Alertas de vencimiento y de costo
  UPDATE ecai.config SET valor = '[{"nombre":"KEY_TEST","proveedor":"x","vence":"2000-01-01","avisos_dias":[15,7]}]' WHERE clave = 'credenciales';
  ASSERT EXISTS (SELECT 1 FROM jsonb_array_elements(ecai.alertas_revisar()) a WHERE a->>'clave' LIKE 'vence:KEY_TEST:%:7'), 'aviso de vencimiento';
  PERFORM ecai.alertas_revisar();
  ASSERT (SELECT count(*) FROM ecai.alertas WHERE clave LIKE 'vence:KEY_TEST:%') = 1, 'el aviso no se repite';
  PERFORM ecai.alerta_marcar_enviada((SELECT clave FROM ecai.alertas WHERE clave LIKE 'vence:KEY_TEST:%'));
  ASSERT NOT EXISTS (SELECT 1 FROM jsonb_array_elements(ecai.alertas_revisar()) a WHERE a->>'clave' LIKE 'vence:KEY_TEST:%'), 'enviado no vuelve a salir';
  ASSERT EXISTS (SELECT 1 FROM ecai.alertas WHERE tipo = 'costo' AND clave LIKE '%:bloqueo'), 'alerta de bloqueo (límite mensual de 0.5 de la prueba 6)';
  RAISE NOTICE 'PASS 15 alertas de vencimiento y costo';
  -- 16. Modelos bloqueados y costo por modelo real
  UPDATE ecai.modelos SET modelo = 'gpt-6.3-astra' WHERE rol = 'clasificador';
  BEGIN
    PERFORM ecai.prompt_obtener('sistema.prueba_humo');
    RAISE EXCEPTION 'debió fallar';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM = 'debió fallar' THEN RAISE; END IF;
  END;
  UPDATE ecai.modelos SET modelo = 'gpt-6-luna' WHERE rol = 'clasificador';
  ASSERT ecai.prompt_obtener('sistema.prueba_humo')->>'modelo' = 'gpt-6-luna', 'modelo permitido';
  ASSERT (SELECT modelo FROM ecai.modelos WHERE rol = 'planificador') = 'gpt-6.2-sol', 'planificador sin astra';
  r := ecai.registrar_consumo(e, 'TEST', 'prueba', 'clasificador', 'gpt-5.4-mini', '{"prompt_tokens":1000000,"completion_tokens":0}');
  ASSERT (r->>'costo_usd')::numeric = 0.75, format('precio del modelo real, obtenido %s', r->>'costo_usd');
  ASSERT EXISTS (SELECT 1 FROM ecai.v_consumo_detalle WHERE workflow = 'TEST' AND modelo = 'gpt-5.4-mini'), 'consumo detallado';
  RAISE NOTICE 'PASS 16 modelos bloqueados y costo por modelo';
  -- 17. Taxonomía, público declarado, contenido y clasificación v2 con consistencia
  INSERT INTO ecai.mc_estructura (audiencia_id, tipo, id, nombre, datos) VALUES ('L1', 'segmento', '777', 'Nuevos: Menos interesados', '{}')
    ON CONFLICT DO NOTHING;
  r := ecai.mc_guardar_destinatarios('C1', '{"segment_opts":{"saved_segment_id":777,"match":"all"}}');
  ASSERT r->>'descripcion' = 'Segmento: Nuevos: Menos interesados' AND r->>'publico_declarado' = 'nuevos_suscriptos', format('segmento resuelto: %s', r);
  r := ecai.mc_guardar_destinatarios('C1', '{"segment_opts":{"match":"any","conditions":[{"condition_type":"StaticSegment","field":"static_segment","op":"static_is","value":999}]}}');
  ASSERT r->>'tipo' = 'condiciones' AND (r->>'resuelto')::boolean = false, 'etiqueta inexistente queda sin resolver';
  ASSERT ecai.mc_guardar_destinatarios('C1', '{"list_id":"L1"}')->>'publico_declarado' = 'toda_la_audiencia', 'sin segmento';
  r := ecai.mc_guardar_contenido('C1', 'Hola *|FNAME|* mirá https://tienda.ejemplo/aire?x=1 y https://tienda.ejemplo/b' || chr(10) || 'Fin');
  ASSERT (r->>'enlaces')::int = 2 AND (SELECT texto FROM ecai.mc_contenidos WHERE campana_id = 'C1') NOT LIKE '%http%', 'contenido sin direcciones';
  ASSERT (SELECT dominios FROM ecai.mc_contenidos WHERE campana_id = 'C1') = ARRAY['tienda.ejemplo'], 'dominios';
  ASSERT (ecai.mc_senales_asunto('¡Hasta 20% OFF y 6 cuotas! Últimas horas') ->> 'descuento_pct')::int = 20, 'señal de descuento';
  ASSERT (ecai.mc_senales_asunto('Hasta 20% OFF')->>'emoji')::boolean = false, 'sin emoji';
  r := ecai.mc_guardar_clasificacion_v2(e, 'C1', 998, 1, 'gpt-6-luna', '{"categoria_principal":"climatizacion","categorias_secundarias":["climatizacion","audio_video","inventada"],"ocasion":"navidad","tipo_contenido":"promocion_descuento","objetivo_comercial":"venta_directa","formato":"zzz","publico_inferido":"consumidor_final","confianza":{"global":0.9,"categoria":0.95}}', '{"tokens_input":100,"tokens_output":50,"costo_usd":0.00004,"usa_contenido":true}');
  ASSERT jsonb_array_length(r->'validacion') = 2, format('dos códigos inválidos: %s', r);
  ASSERT (SELECT categorias_secundarias = ARRAY['audio_video'] AND formato = 'desconocido' AND publico_declarado = 'toda_la_audiencia' AND confianza = 0.9
          FROM ecai.mc_clasificacion WHERE campana_id = 'C1' AND prompt_version = 998 AND corrida = 1), 'clasificación v2 normalizada';
  r := ecai.mc_guardar_clasificacion_v2(e, 'C1', 998, 2, 'gpt-6-luna', '{"categoria_principal":"climatizacion","categorias_secundarias":["audio_video"],"ocasion":"ninguna","tipo_contenido":"promocion_descuento","objetivo_comercial":"venta_directa","formato":"desconocido","publico_inferido":"consumidor_final","confianza":{"global":0.7}}');
  ASSERT (SELECT igual_categoria AND igual_secundarias AND NOT igual_ocasion FROM ecai.v_clasificacion_consistencia WHERE campana_id = 'C1' AND prompt_version = 998), 'consistencia entre corridas';
  INSERT INTO ecai.mc_muestras (muestra, campana_id, estrato, repetir) VALUES ('TEST', 'C1', '{}', true);
  ASSERT jsonb_array_length(ecai.mc_muestra_para_clasificar('TEST', 997, 2)) = 1 AND jsonb_array_length(ecai.mc_muestra_para_clasificar('TEST', 998, 2)) = 0, 'lote por corrida';
  ASSERT ecai.mc_muestra_para_clasificar('TEST', 997, 1)->0->>'contenido' LIKE '%[enlace]%', 'el lote lleva el contenido';
  ASSERT jsonb_array_length(ecai.mc_muestra_pendientes_mailchimp('TEST')) = 0, 'sin pendientes de Mailchimp';
  ASSERT (SELECT sistema LIKE '%energia_solar%' FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v2 taxonomía%'), 'prompt v2 con taxonomía';
  RAISE NOTICE 'PASS 17 taxonomía y clasificación v2';
  -- 18. Evidencia textual verificada
  r := ecai.mc_guardar_clasificacion_v3(e, 'C1', 996, 1, 'gpt-6-luna', '{"categoria_principal":"climatizacion","publico_inferido":"consumidor_final","evidencia":{"categoria":"mirá  [ENLACE]","ocasion":"texto que no está","formato":null}}');
  ASSERT (r->'evidencia_verificada'->>'categoria')::boolean AND NOT (r->'evidencia_verificada'->>'ocasion')::boolean
         AND r->'evidencia_verificada'->'formato' = 'null'::jsonb, format('verificación de citas: %s', r);
  ASSERT (SELECT evidencia->>'ocasion' FROM ecai.mc_clasificacion WHERE campana_id = 'C1' AND prompt_version = 996) = 'texto que no está', 'evidencia guardada';
  ASSERT (SELECT sistema LIKE '%evidencia: objeto con una cita%' FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v3 evidencia%'), 'prompt v3 con evidencia';
  RAISE NOTICE 'PASS 18 evidencia textual verificada';
  -- 19. Taxonomía v2, equivalencias, declarado, mecanismos, marcas, geografía, clasificación v4 y revisión
  ASSERT (SELECT count(*) FROM ecai.taxonomia_v2 WHERE dimension = 'categoria' AND nivel = 2) = 54, 'subcategorías v2';
  ASSERT (SELECT count(*) FROM ecai.taxonomia_v2 WHERE codigo IN ('desconocido','no_aplica') AND desde_version = '2.0') = 26, 'especiales en 13 dimensiones';
  ASSERT (SELECT count(DISTINCT (dimension_v1, codigo_v1)) FROM ecai.taxonomia_equivalencias) = 63, 'los 63 códigos v1 tienen equivalencia';
  ASSERT NOT EXISTS (SELECT 1 FROM ecai.taxonomia_equivalencias e WHERE NOT ecai.tax2_valida(e.dimension_v2, e.codigo_v2)), 'equivalencias válidas';
  ASSERT ecai.tax2_normalizar('categoria', 'Electricidad') = 'electricidad.general' AND ecai.tax2_normalizar('categoria', 'zzz') IS NULL
     AND ecai.tax2_normalizar('ocasion', 'ninguna') = 'no_aplica' AND ecai.tax2_normalizar('formato', NULL) = 'desconocido', 'normalización';
  ASSERT ecai.tax2_normalizar_lista('perfil', '["electricista","no_aplica","x"]')->'ok' = '["electricista"]'
     AND ecai.tax2_normalizar_lista('perfil', '["electricista","no_aplica","x"]')->'invalidos' = '["x"]', 'listas';
  ASSERT (SELECT (valor->>'educacion')::numeric FROM ecai.config WHERE clave = 'estrategia.mezcla_objetivo') = 0.5, 'mezcla 50/20/30 configurable';
  ASSERT ecai.mc_mecanismos_reglas('Hasta 20% OFF en 6 cuotas sin interés y envío gratis. Sólo por hoy') =
         ARRAY['descuento_porcentaje','cuotas_sin_interes','envio_gratis','oferta_tiempo_limitado'], 'mecanismos por reglas';
  INSERT INTO ecai.mc_estructura (audiencia_id, tipo, id, nombre, datos) VALUES ('L1', 'etiqueta', '901', 'Electricistas', '{}'),
    ('L1', 'etiqueta', '902', 'Segmento: VIP', '{}'), ('L1', 'etiqueta', '903', 'EMPLEADO', '{}') ON CONFLICT DO NOTHING;
  PERFORM ecai.mc_guardar_destinatarios('C1', '{"segment_opts":{"match":"any","conditions":[{"condition_type":"StaticSegment","field":"static_segment","op":"static_is","value":901},{"condition_type":"StaticSegment","field":"static_segment","op":"static_is","value":902},{"condition_type":"StaticSegment","field":"static_segment","op":"static_not","value":903}]}}');
  r := ecai.mc_declarado_v2('C1');
  ASSERT r->'perfil' = '["electricista"]' AND r->'comportamiento' = '["alto_valor"]', format('declarado v2 sin las excluidas: %s', r);
  ASSERT ecai.marca_normalizar('Schneider') = 'schneider_electric' AND ecai.marca_normalizar('LEDVACE') = 'ledvance', 'alias de marcas';
  r := ecai.mc_guardar_clasificacion_v4(e, 'C1', 995, 1, 'gpt-6-luna', '{"categoria_principal":"electricidad.proteccion","categorias_secundarias":["electricidad.proteccion","iluminacion","zzz"],"seccion_inferida":"beneficios_electro","objetivo_principal":"conversion","objetivo_secundario":"conversion","tipo_contenido":"promocional","formato":"producto_destacado","nivel_tecnico":"intermedio","perfil_inferido":["electricista"],"ciclo_inferido":[],"mecanismos":["envio_gratis","regalo"],"marcas":["Schneider","Marca Nueva SA"],"alcance":"provincial","geografia":{"provincias":["Misiones","Atlantida"],"localidades":["Oberá"],"sucursales":[]},"canales":["tienda_online"],"ocasion":"ninguna","confianza":{"global":0.8,"categoria":0.9},"evidencia":{"categoria":"mirá [enlace]"}}', '{"usa_contenido":true,"costo_usd":0.0001}');
  ASSERT jsonb_array_length(r->'validacion') = 2 AND r->'marcas_propuestas' = '["marca_nueva_sa"]' AND r->'geografia_propuesta' = '["localidad:obera"]', format('v4: %s', r);
  ASSERT (SELECT categorias_secundarias = ARRAY['iluminacion.general'] AND objetivo_secundario = 'no_aplica' AND ciclo_inferido = ARRAY['desconocido']
            AND ocasion = 'no_aplica' AND marcas = ARRAY['schneider_electric','marca_nueva_sa'] AND perfil_declarado = ARRAY['electricista']
            AND geografia->'provincias' = '["misiones"]' AND (evidencia_verificada->>'categoria')::boolean
          FROM ecai.mc_clasificacion_v2 WHERE campana_id = 'C1' AND prompt_version = 995), 'clasificación v4 normalizada';
  ASSERT EXISTS (SELECT 1 FROM ecai.v_marcas_propuestas WHERE codigo = 'marca_nueva_sa' AND campanas_n = 1), 'marca nueva para el resumen semanal';
  PERFORM ecai.mc_guardar_clasificacion_v4(e, 'C1', 995, 2, 'gpt-6-luna', '{"categoria_principal":"electricidad.proteccion","perfil_inferido":["electricista"],"mecanismos":["envio_gratis"]}');
  ASSERT (SELECT igual_categoria AND igual_perfil AND igual_mecanismos AND NOT igual_seccion FROM ecai.v_clasificacion_v2_consistencia WHERE campana_id = 'C1' AND prompt_version = 995), 'consistencia v2';
  ASSERT ecai.mc_revision_guardar('[{"campana":"C1","version":995,"campo":"categoria_principal","revisor":"claude","veredicto":"correcto"},{"campana":"C1","version":995,"campo":"seccion_inferida","revisor":"claude","veredicto":"incorrecto"},{"campana":"C1","version":995,"campo":"formato","revisor":"claude","veredicto":"ambiguo"}]') = 3, 'revisión guardada';
  ASSERT (SELECT precision FROM ecai.v_precision_v2 WHERE prompt_version = 995 AND campo = 'categoria_principal') = 1.00, 'precisión por campo';
  ASSERT (SELECT confianza_declarada FROM ecai.v_confianza_vs_precision WHERE prompt_version = 995 LIMIT 1) IS NOT NULL, 'calibración';
  ASSERT jsonb_array_length(ecai.mc_muestra_para_clasificar_v2('TEST', 995, 1)) = 0 AND jsonb_array_length(ecai.mc_muestra_para_clasificar_v2('TEST', 994, 1)) = 1, 'lote v2';
  ASSERT EXISTS (SELECT 1 FROM ecai.v_clasificacion_v1_en_v2 WHERE campana_id = 'C1' AND tipo = 'directa'), 'v1 traducida a v2';
  ASSERT ecai.prompt_obtener('clasificacion.campana')->>'sistema' LIKE '%electricidad.domotica%' AND ecai.prompt_obtener('clasificacion.campana')->>'sistema' LIKE '%profesional_sin_distinguir%', 'prompt v4 activo';
  ASSERT (ecai.taxonomia_validar_catalogo()->>'disponible') IS NOT NULL, 'validación de catálogo';
  RAISE NOTICE 'PASS 19 taxonomía v2 y clasificación v4';

  -- 20. Taxonomía 2.1 y clasificación v5
  ASSERT EXISTS (SELECT 1 FROM ecai.taxonomia_versiones WHERE version = '2.1' AND migracion = '012'), 'versión 2.1 registrada';
  ASSERT ecai.tax2_valida('ocasion', 'reyes') AND ecai.tax2_valida('ocasion', 'evento_deportivo') AND ecai.tax2_valida('vigencia', 'hasta_agotar_stock')
     AND NOT ecai.tax2_valida('mecanismo', 'oferta_tiempo_limitado') AND ecai.tax2_valida('vigencia', 'no_aplica'), 'códigos 2.1';
  ASSERT (SELECT count(*) FROM ecai.taxonomia_v2 WHERE grupo = 'temporada_fiestas') = 3, 'temporada de fiestas';
  ASSERT ecai.mc_vigencia_reglas('Sólo por hoy, hasta agotar stock, del 22 al 28 de junio') = ARRAY['fecha_limite','solo_hoy','hasta_agotar_stock'], 'vigencia por reglas';
  ASSERT ecai.mc_mecanismos_reglas_v5('Descuentos especiales y préstamo personal en 12 cuotas sin interés. Últimos días') = ARRAY['descuento_sin_detalle','cuotas_sin_interes','prestamo_personal'], 'mecanismos v5';
  ASSERT ecai.mc_mecanismos_reglas_v5('20% de descuento en luminarias') = ARRAY['descuento_porcentaje'], 'sin detalle cede ante porcentaje';
  ASSERT ecai.marca_normalizar('Naranja') = 'naranja_x' AND ecai.marca_normalizar('VI UMI') = 'viumi'
     AND (SELECT tipo FROM ecai.marcas WHERE codigo = 'electro_misiones') = 'institucional', 'marcas por tipo';
  UPDATE ecai.mc_segmentos_campana SET tipo = 'condiciones', descripcion = 'Segmento: todos menos ( Misiones,Rebotes, empresas y Tecnologia S.A)' WHERE campana_id = 'C1';
  ASSERT ecai.mc_declarado_v3('C1')->'provincias_excluidas' = '["misiones"]' AND ecai.mc_declarado_v3('C1')->'provincias' = '[]', format('exclusiones: %s', ecai.mc_declarado_v3('C1'));
  r := ecai.mc_guardar_clasificacion_v5(e, 'C1', 996, 1, 'gpt-6-luna', '{"categoria_principal":"herramientas.electricas","seccion_inferida":"beneficios_electro","objetivo_principal":"conversion","tipo_contenido":"promocional","formato":"catalogo_ofertas","nivel_tecnico":"basico","perfil_inferido":["profesional_sin_distinguir","consumidor_proyecto"],"mecanismos":["plan_canje","oferta_tiempo_limitado"],"vigencia":["fecha_limite"],"marcas":["Bosch","Naranja X","Electro Misiones"],"medios_pago":[],"entidades_financieras":["Banco Macro"],"canales":["sucursal_fisica"],"ocasion":"reyes","confianza":{"global":0.9}}', '{"costo_usd":0.0001}');
  ASSERT (SELECT marcas = ARRAY['bosch'] AND medios_pago = ARRAY['naranja_x'] AND marcas_institucionales = ARRAY['electro_misiones']
            AND entidades_financieras = ARRAY['banco_macro'] AND canales = ARRAY['desconocido'] AND vigencia = ARRAY['fecha_limite']
            AND mecanismos = ARRAY['plan_canje'] AND ocasion = 'reyes' AND provincias_excluidas = ARRAY['misiones'] AND taxonomia_version = (SELECT valor #>> '{}' FROM ecai.config WHERE clave = 'taxonomia.version_vigente')
            AND jsonb_array_length(reglas_aplicadas) = 2 AND jsonb_array_length(validacion) = 1
          FROM ecai.mc_clasificacion_v2 WHERE campana_id = 'C1' AND prompt_version = 996), format('clasificación v5: %s', r);
  PERFORM ecai.mc_guardar_clasificacion_v5(e, 'C1', 996, 2, 'gpt-6-luna', '{"categoria_principal":"herramientas.electricas","vigencia":["fecha_limite"],"medios_pago":["Naranja"]}');
  ASSERT (SELECT igual_categoria AND igual_vigencia AND igual_medios_pago FROM ecai.v_clasificacion_v2_consistencia_v5 WHERE campana_id = 'C1' AND prompt_version = 996), 'consistencia v5';
  ASSERT (SELECT pct_desconocido FROM ecai.v_clasificacion_v2_especiales WHERE prompt_version = 996 AND campo = 'canales') = 100.0, 'porcentaje de desconocidos';
  ASSERT (SELECT sistema LIKE '%hasta_agotar_stock%' AND sistema NOT LIKE '%oferta_tiempo_limitado%' FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v5 taxonomía 2.1%'), 'prompt v5';
  ASSERT NOT EXISTS (SELECT 1 FROM ecai.memoria WHERE fuente_conocimiento <> 'campanas_propias'), 'fuente de los aprendizajes';
  RAISE NOTICE 'PASS 20 taxonomía 2.1 y clasificación v5';
  -- 21. Taxonomía 2.2, clasificación v6 y cola
  ASSERT (SELECT version FROM ecai.taxonomia_versiones WHERE vigente) = '2.2' AND (SELECT valor #>> '{}' FROM ecai.config WHERE clave = 'taxonomia.version_vigente') = '2.2', 'versión vigente 2.2';
  ASSERT ecai.tax2_valida('linea_producto', 'profesional') AND ecai.tax2_valida('linea_producto', 'no_aplica'), 'línea de producto';
  ASSERT ecai.marca_generica_pago('Todas las tarjetas') AND ecai.marca_generica_pago('tarjetas de crédito') AND NOT ecai.marca_generica_pago('Naranja X'), 'tarjetas genéricas';
  ASSERT 'combo_pack' = ANY (ecai.mc_mecanismos_reglas_v6('Heladera + cocina + ventilador en cuotas sin interés'))
     AND 'combo_pack' = ANY (ecai.mc_mecanismos_reglas_v6('Llevá 2x1 en lámparas'))
     AND NOT 'combo_pack' = ANY (ecai.mc_mecanismos_reglas_v6('Cable 2x1.5 mm unipolar')), 'combos por regla';
  ASSERT ecai.mc_canal_online_explicito('Usá los cupones según el monto de tu carrito') AND NOT ecai.mc_canal_online_explicito('Visita nuestra tienda ([enlace])'), 'carrito online';
  UPDATE ecai.mc_campanas SET asunto = 'Heladera + cocina en 12 cuotas', titulo = 'Campaña 16/08', datos = jsonb_set(COALESCE(datos, '{}'), '{settings}', '{"preview_text":"Usá los cupones según tu carrito"}') WHERE id = 'C1';
  r := ecai.mc_guardar_clasificacion_v6(e, 'C1', 993, 1, 'gpt-6-luna', '{"categoria_principal":"climatizacion.ventilacion","categorias_secundarias":["climatizacion.aire_acondicionado"],"formato":"desconocido","perfil_inferido":["desconocido"],"linea_producto":"hogar","mecanismos":["cuotas_sin_interes"],"medios_pago":["Todas las tarjetas","Naranja X"],"canales":["desconocido"],"ocasion":"desconocido","confianza":{"global":0.8}}', '{"costo_usd":0.0001}');
  ASSERT (SELECT linea_producto = 'hogar' AND medios_pago = ARRAY['naranja_x'] AND mecanismos @> ARRAY['combo_pack','cuotas_sin_interes']
            AND canales = ARRAY['tienda_online'] AND ocasion = 'desconocido' AND NOT 'fecha_limite' = ANY (vigencia_reglas) AND formato_origen = 'modelo'
            AND reglas_aplicadas @> '[{"regla":"condicion_pago_generica"},{"regla":"combo_explicito"},{"regla":"carrito_online_explicito"}]'
          FROM ecai.mc_clasificacion_v2 WHERE campana_id = 'C1' AND prompt_version = 993), format('clasificación v6: %s', r);
  ASSERT NOT EXISTS (SELECT 1 FROM ecai.marcas WHERE codigo = 'todas_las_tarjetas' AND estado <> 'rechazada'), 'tarjetas genéricas no se proponen como marca';
  INSERT INTO ecai.mc_campanas (id, asunto, enviada_en) VALUES ('C9', 'Heladera + cocina en 12 cuotas', now()) ON CONFLICT (id) DO UPDATE SET asunto = EXCLUDED.asunto, enviada_en = EXCLUDED.enviada_en;
  UPDATE ecai.mc_campanas SET enviada_en = now() - interval '3 days' WHERE id = 'C1';
  PERFORM ecai.mc_guardar_clasificacion_v6(e, 'C9', 993, 1, 'gpt-6-luna', '{"formato":"catalogo_ofertas"}');
  ASSERT ecai.mc_formato_heredar(993) = 1, 'una campaña hereda formato';
  ASSERT (SELECT formato = 'catalogo_ofertas' AND formato_origen = 'inferido' AND formato_referencia = 'C9'
          FROM ecai.mc_clasificacion_v2 WHERE campana_id = 'C1' AND prompt_version = 993), 'formato heredado e identificado como inferido';
  ASSERT ecai.mc_formato_heredar(993) = 0, 'herencia idempotente';
  INSERT INTO ecai.mc_muestras (muestra, campana_id, estrato, repetir) VALUES ('TEST6', 'C1', '{}', true), ('TEST6', 'C9', '{}', false);
  r := ecai.mc_cola_tomar('TEST6', 992, 2);
  ASSERT jsonb_array_length(r) = 2 AND r->0->>'corrida' = '1', format('cola toma corrida 1 primero: %s', r);
  ASSERT jsonb_array_length(ecai.mc_cola_tomar('TEST6', 992, 5)) = 1, 'reservadas no se vuelven a tomar';
  ASSERT ecai.mc_cola_resultado('C1', 992, 1, false, 'error de prueba') = 'pendiente', 'error en la cola';
  ASSERT ecai.mc_cola_resultado('C9', 992, 1, true) = 'hecha', 'resultado en la cola';
  UPDATE ecai.mc_cola_clasificacion SET reservada_en = now() - interval '1 hour', intentos = 3 WHERE campana_id = 'C1' AND prompt_version = 992 AND corrida = 1;
  ASSERT jsonb_array_length(ecai.mc_cola_tomar('TEST6', 992, 5)) = 0, 'nada más para tomar';
  ASSERT (SELECT estado FROM ecai.mc_cola_clasificacion WHERE campana_id = 'C1' AND prompt_version = 992 AND corrida = 1) = 'fallida', 'tres intentos y queda fallida';
  ASSERT ecai.mc_cola_tomar('TEST6', 993, 5)->0->>'corrida' = '2' AND jsonb_array_length(ecai.mc_cola_tomar('TEST6', 993, 5)) = 0, 'lo ya clasificado no se repite';
  ASSERT (SELECT sum(campanas) FROM ecai.v_cola_clasificacion WHERE muestra = 'TEST6') = 6, 'vista de la cola';
  ASSERT NOT EXISTS (SELECT 1 FROM ecai.mc_muestras a JOIN ecai.mc_muestras b USING (campana_id) WHERE a.muestra = 'independiente_20' AND b.muestra NOT IN ('independiente_20','historico_335')), 'las 20 reservadas no estuvieron en otras muestras';
  ASSERT (SELECT sistema LIKE '%PROTAGONISMO%' AND sistema LIKE '%linea_producto: profesional%' FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v6 taxonomía 2.2%'), 'prompt v6';
  RAISE NOTICE 'PASS 21 taxonomía 2.2, clasificación v6 y cola';
  -- 22. Prompt v7 (regresión)
  ASSERT ecai.prompt_obtener('clasificacion.campana')->>'sistema' LIKE '%nunca como multicategoría%' AND ecai.prompt_obtener('clasificacion.campana')->>'sistema' LIKE '%PROTAGONISMO%', 'prompt v7 activo';
  ASSERT ecai.mc_canal_online_explicito('Taladro BOSCH Ver Producto ([enlace])'), 'Ver producto es venta online';
  RAISE NOTICE 'PASS 22 prompt v7';
  -- 23. Conocimiento histórico orientativo
  ASSERT (SELECT count(*) FROM ecai.v_conocimiento_agentes WHERE clave LIKE 'hist.%' OR clave LIKE 'corr.%' OR clave LIKE 'hip.%') >= 20, 'conocimiento cargado';
  ASSERT NOT EXISTS (SELECT 1 FROM ecai.memoria WHERE uso = 'regla_aprobada'), 'ningún aprendizaje es regla obligatoria';
  ASSERT (SELECT bool_and(estado = 'propuesta') FROM ecai.memoria WHERE naturaleza IN ('hipotesis','recomendacion') AND clave LIKE 'hip.%'), 'hipótesis quedan propuestas';
  BEGIN
    UPDATE ecai.memoria SET uso = 'regla_aprobada', confirmado_por = NULL, estado = 'propuesta' WHERE clave = 'hip.h1_educacion';
    RAISE EXCEPTION 'debió fallar';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  RAISE NOTICE 'PASS 23 conocimiento histórico';
  -- 24. Fuentes, versiones y aprobaciones (Etapa 3, Fase A)
  ASSERT NOT (ecai.fuente_url_permitida('https://www.electromisiones.com.ar/disyuntor')->>'permitida')::boolean, 'ecommerce bloqueado';
  ASSERT ecai.fuente_url_permitida('https://img.electromisiones.com.ar/a.jpg')->>'motivo' = 'dominio_bloqueado', 'subdominio del ecommerce bloqueado';
  ASSERT ecai.fuente_url_permitida('https://ejemplo.com/x')->>'motivo' = 'dominio_no_aprobado', 'dominio no aprobado';
  ASSERT ecai.fuente_url_permitida('http://www.se.com/ar/es/')->>'motivo' = 'solo_https', 'solo https';
  ASSERT (ecai.fuente_url_permitida('https://www.se.com/ar/es/faqs/x')->>'permitida')::boolean, 'fabricante aprobado';
  ASSERT (ecai.fuente_url_permitida('https://new.abb.com/low-voltage')->>'permitida')::boolean, 'subdominio de fabricante aprobado';
  ASSERT ecai.fuente_registrar('{"url":"https://www.electromisiones.com.ar/p","texto":"x"}')->>'motivo' = 'dominio_bloqueado', 'no se registra el ecommerce';
  r := ecai.fuente_registrar(jsonb_build_object('url','https://www.se.com/ar/es/prueba','titulo','Prueba','texto',
        repeat('El interruptor diferencial protege a las personas contra contactos indirectos detectando corrientes de fuga a tierra. ', 6) || E'\n\n' ||
        repeat('El interruptor termomagnético protege la instalación contra sobrecargas y cortocircuitos. ', 6)));
  ASSERT (r->>'ok')::boolean AND (r->>'fragmentos')::int >= 1, format('fuente registrada: %s', r);
  ASSERT (ecai.fuente_registrar(jsonb_build_object('url','https://www.se.com/ar/es/prueba','texto',
        repeat('El interruptor diferencial protege a las personas contra contactos indirectos detectando corrientes de fuga a tierra. ', 6) || E'\n\n' ||
        repeat('El interruptor termomagnético protege la instalación contra sobrecargas y cortocircuitos. ', 6)))->>'sin_cambios')::boolean, 'misma fuente no se duplica';
  ASSERT jsonb_array_length(ecai.fuentes_buscar('diferencial fuga')) >= 1, 'búsqueda encuentra fragmentos';
  ASSERT ecai.fuentes_buscar('diferencial fuga')->0->>'url' = 'https://www.se.com/ar/es/prueba', 'búsqueda devuelve la URL';
  ASSERT ecai.fuente_proponer('https://www.nuevo-fabricante.com/doc', 'Nuevo', 'fabricante', 'material técnico', 'investigador') = 'propuesto', 'fuente propuesta';
  ASSERT NOT (ecai.fuente_url_permitida('https://www.nuevo-fabricante.com/doc')->>'permitida')::boolean, 'propuesta no se descarga hasta aprobarse';
  r := ecai.contenido_version_guardar('{"tipo":"borrador","tema":"diferencial","publico":"consumidor","requiere_revision_tecnica":true,"cuerpo":{"asunto":"a"},"creado_por":"redactor","afirmaciones":[{"afirmacion":"protege personas","fragmento_ids":[1]},{"afirmacion":"sin fuente"}]}');
  ASSERT (r->>'version')::int = 1 AND (r->>'afirmaciones')::int = 2, format('versión 1: %s', r);
  BEGIN
    PERFORM ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, r->>'hash', 'Gustavo', 'aprobador', 'aprobado');
    RAISE EXCEPTION 'debió exigir revisión técnica';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, r->>'hash', 'Gustavo', 'revisor_tecnico', 'aprobado');
    RAISE EXCEPTION 'debió exigir permiso de revisor técnico';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  INSERT INTO ecai.aprobadores (persona, rol, alta_por) VALUES ('Tecnico Prueba', 'revisor_tecnico', 'test');
  BEGIN
    PERFORM ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, 'otrahuella', 'Tecnico Prueba', 'revisor_tecnico', 'aprobado');
    RAISE EXCEPTION 'debió rechazar otra huella';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  PERFORM ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, r->>'hash', 'Tecnico Prueba', 'revisor_tecnico', 'aprobado');
  ASSERT ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, r->>'hash', 'Gustavo', 'aprobador', 'aprobado')->>'estado' = 'aprobado', 'aprobado tras revisión técnica';
  r := ecai.contenido_version_guardar(jsonb_build_object('contenido_id', r->>'contenido_id', 'cuerpo', '{"asunto":"b"}'::jsonb, 'creado_por', 'redactor'));
  ASSERT (r->>'version')::int = 2 AND (SELECT estado FROM ecai.contenidos WHERE id = (r->>'contenido_id')::bigint) = 'pendiente_aprobacion', 'cambio vuelve a pendiente';
  ASSERT NOT EXISTS (SELECT 1 FROM ecai.aprobaciones WHERE objeto_id = r->>'contenido_id' AND invalidada_en IS NULL), 'aprobaciones anteriores invalidadas';
  ASSERT (SELECT afirmaciones_sin_fuente FROM ecai.v_contenidos WHERE id = (r->>'contenido_id')::bigint) = 0, 'vista de contenidos';
  ASSERT ecai.presupuesto_estado(NULL) ? 'limite_etapa3_usd', 'presupuesto de la etapa 3';
  RAISE NOTICE 'PASS 24 fuentes, versiones y aprobaciones';
  -- 25. Prototipo: prompts, revisor independiente y revisiones
  ASSERT ecai.prompt_obtener('revisor.contenido')->>'modelo' <> ecai.prompt_obtener('redactor.contenido')->>'modelo', 'revisor con modelo distinto del redactor';
  ASSERT position(repeat(chr(123),2) || 'observaciones' || repeat(chr(125),2) in ecai.prompt_obtener('investigador.dossier')->>'plantilla') > 0, 'variables convertidas';
  ASSERT position('[[' in ecai.prompt_obtener('redactor.contenido')->>'plantilla') = 0, 'sin corchetes dobles';
  r := ecai.contenido_version_guardar('{"tipo":"borrador","tema":"t25","publico":"instalador","cuerpo":{"asunto":"x"},"creado_por":"redactor","afirmaciones":[{"afirmacion":"a","fragmento_ids":[1]}]}');
  ASSERT (ecai.contenido_revision_guardar(jsonb_build_object('contenido_id', r->>'contenido_id', 'version', 1, 'veredicto', 'requiere_cambios', 'puntaje', 6,
          'afirmaciones_verificadas', '[{"n":1,"respaldada":false,"nota":"no coincide"}]'::jsonb))->>'hash') = r->>'hash', 'revisión atada a la huella';
  ASSERT (SELECT x.verificada = false FROM ecai.contenido_afirmaciones x WHERE x.contenido_id = (r->>'contenido_id')::bigint AND x.n = 1), 'afirmación marcada';
  ASSERT (ecai.contenido_revision_guardar('{"tipo":"prueba_errores_sembrados","veredicto":"rechazar","hallazgos":[1,2,3,4]}')->>'ok')::boolean, 'prueba sembrada sin contenido';
  BEGIN
    PERFORM ecai.contenido_revision_guardar('{"tipo":"revision","veredicto":"x"}');
    RAISE EXCEPTION 'debió exigir contenido';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  ASSERT jsonb_array_length(ecai.fuentes_resumen()) >= 1, 'resumen de fuentes';
  RAISE NOTICE 'PASS 25 prototipo';
  -- 26. Búsqueda por relevancia: no exige todas las palabras y entiende sinónimos
  ASSERT jsonb_array_length(ecai.fuentes_buscar('diferencias termomagnético diferencial')) >= 1, 'consulta con palabras ausentes igual encuentra';
  ASSERT jsonb_array_length(ecai.fuentes_buscar('disyuntor')) >= 1, 'sinónimo disyuntor encuentra diferencial';
  ASSERT jsonb_array_length(ecai.fuentes_buscar('')) = 0, 'consulta vacía';
  RAISE NOTICE 'PASS 26 búsqueda por relevancia';
  -- 27. Parámetros versionados y calidad editorial
  ASSERT ecai.parametros_vigentes()->'editorial.extension_email'->'valor'->'consumidor final'->>'max' = '250', 'extensión vigente';
  ASSERT NOT ecai.parametros_vigentes() ? 'editorial.secciones_identidad', 'propuesta no vigente';
  ASSERT ecai.parametros_vigentes(CURRENT_DATE, NULL, true)->'editorial.secciones'->>'estado' = 'propuesto', 'propuesta visible en pruebas';
  PERFORM ecai.parametro_proponer('editorial.extension_email', '{"consumidor final": {"min": 120, "max": 200}}', 'investigador', 'prueba');
  ASSERT ecai.parametros_vigentes()->'editorial.extension_email'->>'version' = '1', 'propuesta de la IA no cambia la vigente';
  BEGIN
    PERFORM ecai.parametro_aprobar('editorial.extension_email', 2, 'investigador');
    RAISE EXCEPTION 'debió exigir aprobador';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  PERFORM ecai.parametro_aprobar('editorial.extension_email', 2, 'Gustavo');
  ASSERT ecai.parametros_vigentes()->'editorial.extension_email'->>'version' = '2', 'aprobada pasa a vigente';
  ASSERT (SELECT estado FROM ecai.parametros_estrategia WHERE clave = 'editorial.extension_email' AND version = 1) = 'reemplazado', 'anterior reemplazada';
  PERFORM ecai.parametro_proponer('editorial.extension_email', '{"consumidor final": {"min": 100, "max": 150}}', 'Gustavo', 'temporal', 'estrategico', 'temporal', CURRENT_DATE - 1, CURRENT_DATE + 1);
  PERFORM ecai.parametro_aprobar('editorial.extension_email', 3, 'Gustavo');
  ASSERT ecai.parametros_vigentes()->'editorial.extension_email'->>'version' = '3', 'temporal tiene precedencia';
  ASSERT ecai.parametros_vigentes(CURRENT_DATE + 5)->'editorial.extension_email'->>'version' = '2', 'fuera de fecha vuelve la global';
  ASSERT ecai.prompt_obtener('revisor.editorial')->>'modelo' <> ecai.prompt_obtener('redactor.contenido')->>'modelo', 'revisor editorial independiente';
  ASSERT (ecai.prompt_obtener('redactor.contenido')->>'version')::int >= 2, 'redactor v2 o posterior activo';
  ASSERT ecai.parametros_huella(ecai.parametros_vigentes()) LIKE 'parametros %', 'huella';
  r := ecai.ejecucion_iniciar('t27', 'x');
  PERFORM ecai.ejecucion_cerrar((r->>'ejecucion_id')::uuid, '{"a":1}');
  ASSERT ecai.ejecucion_cerrar((r->>'ejecucion_id')::uuid, '{"b":2}') ? 'costo_usd', 'cierre tolerante dos veces';
  RAISE NOTICE 'PASS 27 parámetros y calidad editorial';
  -- 28. Fase C: restricciones inviolables, encargo_contexto, derivación y productos
  BEGIN
    PERFORM ecai.parametro_proponer('correccion.limites', '{"max_rondas_correccion": 9, "max_usd_por_contenido": 0.4}', 'Gustavo', 'prueba', 'operativo');
    RAISE EXCEPTION 'debió rechazar rondas por encima del techo';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM ecai.parametro_proponer('publicacion.revision_tecnica', '{"obligatoria_para": ["normativa"]}', 'Gustavo', 'prueba');
    RAISE EXCEPTION 'debió impedir relajar la revisión técnica';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM ecai.parametro_proponer('fuentes.autorizadas', '{"dominios": ["electromisiones.com.ar"]}', 'Gustavo', 'prueba');
    RAISE EXCEPTION 'debió rechazar un dominio no aprobado';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM ecai.parametro_proponer('ia.modelos_por_rol', '{"roles": {"redactor": {"modelo": "gpt-6.3-astra"}}}', 'Gustavo', 'prueba');
    RAISE EXCEPTION 'debió rechazar un modelo bloqueado';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  BEGIN
    PERFORM ecai.parametro_proponer('seguridad.prestashop', '{"permitir": true}', 'Gustavo', 'prueba');
    RAISE EXCEPTION 'debió rechazar una clave fuera del catálogo';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  ASSERT (SELECT estado FROM ecai.parametros_estrategia WHERE clave = 'editorial.secciones_identidad' AND version = 1) = 'rechazado', 'identidad atada a público rechazada';
  ASSERT ecai.parametros_vigentes()->'editorial.extension_articulo'->>'estado' = 'vigente', 'extensión del artículo aprobada';
  ASSERT ecai.parametros_vigentes()->'correccion.limites'->'valor'->>'max_rondas_correccion' = '2', 'límites confirmados';
  n := ecai.parametro_revertir('editorial.extension_email', 1, 'Gustavo');
  ASSERT (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'editorial.extension_email' AND version = n) =
         (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'editorial.extension_email' AND version = 1), 'reversión crea versión con el valor viejo';
  PERFORM ecai.parametro_aprobar('editorial.extension_email', n, 'Gustavo');
  -- Electro Aprende para electricistas: sección y público independientes
  p := ecai.encargo_contexto('{"seccion": "electro_aprende", "publico": "electricistas_instaladores", "nivel": "profesional", "objetivo": "educacion", "creatividad": 5, "tema_de_riesgo": true, "intensidad_comercial": 3, "fecha": "2027-02-01"}', true);
  ASSERT p->'encargo'->>'creatividad' = '3', 'tope de creatividad en temas de riesgo';
  ASSERT p->'encargo'->>'intensidad_comercial' = '1', 'intensidad bajada al máximo de la sección';
  ASSERT p->'extension'->'email'->>'min' = '250', 'extensión según el público, no según la sección';
  ASSERT p->>'usa_propuestos' = 'true' AND p->>'huella' LIKE '%propuesto%', 'huella marca propuestos';
  ASSERT jsonb_array_length(p->'restricciones_inviolables') >= 5, 'restricciones en el contexto';
  ASSERT NOT (p->'llamados_accion'->'permitidos' ? 'ver_producto'), 'sin producto con intensidad 1';
  ASSERT p->'llamados_accion'->'permitidos' ? 'capacitacion_academia', 'Academia como destino';
  p := ecai.encargo_contexto('{"seccion": "beneficios_electro", "publico": "consumidor_final", "nivel": "basico", "objetivo": "conversion", "intensidad_comercial": 3}', true);
  ASSERT p->'encargo'->>'intensidad_comercial' = '2', 'techo sin precios verificados';
  BEGIN
    PERFORM ecai.encargo_contexto('{"seccion": "inexistente", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion"}', true);
    RAISE EXCEPTION 'debió rechazar una sección inexistente';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  -- Precedencia en modo prueba: campaña > temporal > global, también con propuestas
  PERFORM ecai.parametro_proponer('editorial.creatividad', (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'editorial.creatividad' AND version = 1) || '{"por_defecto": 1}', 'Gustavo', 't', 'estrategico', 'temporal', DATE '2027-01-15', DATE '2027-01-15');
  PERFORM ecai.parametro_proponer('editorial.creatividad', (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'editorial.creatividad' AND version = 1) || '{"por_defecto": 5}', 'Gustavo', 'c', 'estrategico', 'campana', NULL, NULL, 'camp_prueba');
  ASSERT ecai.encargo_contexto('{"seccion": "preguntale_al_experto", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion", "fecha": "2027-01-16"}', true)->'encargo'->>'creatividad' = '2', 'la sección define la creatividad por defecto';
  ASSERT ecai.encargo_contexto('{"seccion": "preguntale_al_experto", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion", "fecha": "2027-01-15"}', true)->'encargo'->>'creatividad' = '1', 'un temporal pisa el valor de la sección';
  ASSERT ecai.encargo_contexto('{"seccion": "preguntale_al_experto", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion", "fecha": "2027-01-15", "campana": "camp_prueba"}', true)->'encargo'->>'creatividad' = '5', 'la campaña pisa al temporal';
  ASSERT ecai.parametros_vigentes(DATE '2027-01-15', NULL, true)->'editorial.creatividad'->'valor'->>'por_defecto' = '1', 'temporal en su fecha';
  ASSERT ecai.parametros_vigentes(DATE '2027-01-16', NULL, true)->'editorial.creatividad'->'valor'->>'por_defecto' = '3', 'fuera de fecha vuelve la global';
  ASSERT ecai.parametros_vigentes(DATE '2027-01-15', 'camp_prueba', true)->'editorial.creatividad'->'valor'->>'por_defecto' = '5', 'campaña gana a temporal';
  ASSERT NOT (ecai.parametros_vigentes() ? 'editorial.creatividad'), 'sin modo prueba las propuestas no cuentan';
  -- Derivación por falta de evidencia y bloqueo de propuestos
  r := ecai.contenido_version_guardar('{"tipo": "borrador", "tema": "t28", "publico": "consumidor_final", "cuerpo": {"x": 28}, "creado_por": "test", "parametros_version": "parametros abc (editorial.secciones v1 propuesto)", "requiere_revision_tecnica": true}');
  PERFORM ecai.contenido_ciclo_cerrar(jsonb_build_object('contenido_id', r->'contenido_id', 'version_final', 1, 'fin', 'derivado', 'derivar', '[{"problema": "sin fuente"}]'::jsonb));
  ASSERT (SELECT estado FROM ecai.contenidos WHERE id = (r->>'contenido_id')::bigint) = 'derivado_revision_humana', 'queda derivado';
  BEGIN
    PERFORM ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, r->>'hash', 'Gustavo', 'aprobador', 'aprobado');
    RAISE EXCEPTION 'debió bloquear la aprobación de un derivado';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  INSERT INTO ecai.aprobadores (persona, rol, alcance, alta_por) VALUES ('RevisorT28', 'revisor_tecnico', '{contenido}', 'test');
  PERFORM ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, r->>'hash', 'RevisorT28', 'revisor_tecnico', 'aprobado');
  ASSERT (SELECT (derivacion->>'resuelta')::boolean FROM ecai.contenidos WHERE id = (r->>'contenido_id')::bigint), 'revisión técnica resuelve la derivación';
  BEGIN
    PERFORM ecai.contenido_decidir((r->>'contenido_id')::bigint, 1, r->>'hash', 'Gustavo', 'aprobador', 'aprobado');
    RAISE EXCEPTION 'debió bloquear un contenido hecho con parámetros propuestos';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  ASSERT (ecai.productos_buscar('termomagnético 2x16')->'productos'->0->>'codigo_articulo') IS NOT NULL, 'encuentra productos';
  ASSERT NOT (ecai.productos_buscar('termomagnético')->'productos'->0 ? 'precio'), 'sin precio';
  ASSERT ecai.neon_impacto() ? 'tamano_schema_ecai_mb', 'impacto Neon';
  ASSERT (SELECT count(*) FROM ecai.parametros_catalogo WHERE pedido_17) = 18, 'los 17 pedidos (extensión usa dos claves: email y artículo)';
  ASSERT (ecai.prompt_obtener('revisor.contenido')->>'version')::int >= 2, 'revisor técnico v2';
  RAISE NOTICE 'PASS 28 fase C';
  -- 29. Fase D: interfaz (usuarios, sesiones, permisos, auditoría, lenguaje natural)
  DECLARE o text := 'https://ernst.app.n8n.cloud'; cod text; lg jsonb; tk text; cs text; i int; ins bigint;
  BEGIN
    cod := ecai.ui_usuario_alta('prueba.admin', 'Prueba', 'Gustavo', 'administrador', false);
    ASSERT (ecai.ui_activar('prueba.admin', 'codigo-malo', 'una contraseña larga', '10.0.0.1', o)->>'ok')::boolean = false, 'código inválido';
    ASSERT (ecai.ui_activar('prueba.admin', cod, 'corta', '10.0.0.1', o)->>'codigo') = 'password_debil', 'contraseña débil';
    ASSERT (ecai.ui_activar('prueba.admin', cod, 'una contraseña larga', '10.0.0.1', o)->>'ok')::boolean, 'activación';
    ASSERT (ecai.ui_activar('prueba.admin', cod, 'otra contraseña larga', '10.0.0.1', o)->>'ok')::boolean = false, 'código de un solo uso';
    ASSERT ecai.ui_login('prueba.admin', 'una contraseña larga', '10.0.0.1', 'https://otro.sitio')->>'codigo' = 'origen', 'origen ajeno rechazado';
    lg := ecai.ui_login('prueba.admin', 'una contraseña larga', '10.0.0.1', o);
    ASSERT (lg->>'ok')::boolean AND length(lg->>'token') = 64, 'login';
    tk := lg->>'token'; cs := lg->>'csrf';
    ASSERT (SELECT count(*) FROM ecai.ui_sesiones WHERE token_hash = tk) = 0, 'el token no se guarda en claro';
    ASSERT (ecai.api(tk, cs, 'resumen', '{}', '10.0.0.1', o)->>'ok')::boolean, 'resumen';
    ASSERT ecai.api(tk, 'csrf-malo', 'resumen', '{}', '10.0.0.1', o)->>'codigo' = 'csrf', 'csrf';
    ASSERT ecai.api('token-malo', cs, 'resumen', '{}', '10.0.0.1', o)->>'codigo' = 'sesion', 'sesión inválida';
    ASSERT ecai.api(tk, cs, 'resumen', '{}', '10.0.0.1', NULL)->>'codigo' = 'origen', 'sin origen';
    ASSERT ecai.api(tk, cs, 'ejecutar_workflow', '{"id": "x"}', '10.0.0.1', o)->>'codigo' = 'permiso', 'acción fuera de la lista';
    ASSERT jsonb_array_length(ecai.api(tk, cs, 'contenidos_listar', '{}', '10.0.0.1', o)->'datos') >= 0, 'lista de contenidos';
    ASSERT ecai.api(tk, cs, 'parametros_ver', '{}', '10.0.0.1', o)->'datos'->'restricciones_inviolables' ? 'reglas', 'parámetros con restricciones';
    ASSERT ecai.api(tk, cs, 'costos_ver', '{}', '10.0.0.1', o)->'datos' ? 'neon', 'costos con Neon';
    -- lenguaje natural: con presupuesto bloqueado no se llama a la IA
    ASSERT ecai.api(tk, cs, 'instruccion_preparar', '{"texto": "probar bloqueo"}', '10.0.0.1', o)->>'codigo' = 'regla' OR NOT (ecai.presupuesto_estado(NULL)->>'bloqueado')::boolean, 'presupuesto bloqueado frena el intérprete';
    UPDATE ecai.config SET valor = '1000' WHERE clave IN ('limite_costo_mensual_usd', 'limite_costo_ejecucion_usd');
    UPDATE ecai.config SET valor = jsonb_set(valor, '{usd}', '1000') WHERE clave = 'presupuesto.etapa3_pruebas';
    -- lenguaje natural: la interpretación se valida y solo crea propuestas
    lg := ecai.api(tk, cs, 'instruccion_preparar', '{"texto": "En enero priorizá protección para electricistas"}', '10.0.0.1', o);
    ins := (lg->'datos'->>'instruccion_id')::bigint;
    ASSERT lg->'datos'->'catalogo' IS NOT NULL, 'catálogo para el intérprete: ' || lg::text;
    lg := ecai.ui_instruccion_guardar(ins, jsonb_build_object('cambios', jsonb_build_array(
            jsonb_build_object('clave', 'estrategia.prioridades_tematicas', 'alcance', 'temporal', 'desde', '2027-01-01', 'hasta', '2027-01-31', 'resumen', 'enero: protección',
                               'valor_nuevo', '{"temas": [{"tema": "protección eléctrica", "prioridad": "alta"}]}'::jsonb),
            jsonb_build_object('clave', 'seguridad.prestashop', 'alcance', 'global', 'valor_nuevo', '{"permitir": true}'::jsonb),
            jsonb_build_object('clave', 'correccion.limites', 'alcance', 'global', 'valor_nuevo', '{"max_rondas_correccion": 10}'::jsonb)),
          'ideas', '[{"texto": "Curso abierto sobre tableros"}]'::jsonb), 0.01);
    ASSERT (lg->'datos'->'validacion'->'cambios'->0->>'valido')::boolean, 'cambio válido';
    ASSERT NOT (lg->'datos'->'validacion'->'cambios'->1->>'valido')::boolean, 'clave inexistente inválida';
    ASSERT NOT (lg->'datos'->'validacion'->'cambios'->2->>'valido')::boolean, 'techo inviolable';
    lg := ecai.api(tk, cs, 'instruccion_aplicar', jsonb_build_object('instruccion_id', ins, 'seleccion', '[1]'::jsonb), '10.0.0.1', o);
    ASSERT (lg->>'ok')::boolean AND jsonb_array_length(lg->'datos'->'propuestas') = 2, 'aplica 1 cambio y 1 idea';
    ASSERT (SELECT estado FROM ecai.parametros_estrategia WHERE clave = 'estrategia.prioridades_tematicas' ORDER BY version DESC LIMIT 1) = 'propuesto', 'queda propuesto';
    ASSERT ecai.api(tk, cs, 'instruccion_aplicar', jsonb_build_object('instruccion_id', ins, 'seleccion', '[3]'::jsonb), '10.0.0.1', o)->>'codigo' = 'regla', 'no se aplica dos veces';
    -- rol consulta: solo ver
    cod := ecai.ui_usuario_alta('prueba.consulta', 'Consulta', 'Nadie', 'consulta', true);
    PERFORM ecai.ui_activar('prueba.consulta', cod, 'contraseña de consulta', '10.0.0.2', o);
    lg := ecai.ui_login('prueba.consulta', 'contraseña de consulta', '10.0.0.2', o);
    ASSERT ecai.api(lg->>'token', lg->>'csrf', 'parametro_aprobar', '{"clave": "editorial.secciones", "version": 1}', '10.0.0.2', o)->>'codigo' = 'permiso', 'consulta no aprueba';
    ASSERT ecai.api(lg->>'token', lg->>'csrf', 'costos_ver', '{}', '10.0.0.2', o)->>'codigo' = 'permiso', 'consulta no ve costos';
    -- intentos reiterados: 5 fallos bloquean al usuario aunque después ponga bien la contraseña
    FOR i IN 1..5 LOOP PERFORM ecai.ui_login('prueba.consulta', 'mal', '10.0.0.3', o); END LOOP;
    ASSERT ecai.ui_login('prueba.consulta', 'contraseña de consulta', '10.0.0.4', o)->>'codigo' = 'bloqueado', 'bloqueo por usuario';
    FOR i IN 1..20 LOOP PERFORM ecai.ui_login('x' || i, 'mal', '10.0.0.9', o); END LOOP;
    ASSERT ecai.ui_login('prueba.admin', 'una contraseña larga', '10.0.0.9', o)->>'codigo' = 'bloqueado', 'bloqueo por IP';
    -- aprobación atada a identidad y versión: via API, con la persona del usuario
    lg := ecai.api(tk, cs, 'parametro_aprobar', '{"clave": "estrategia.frecuencia", "version": 1}', '10.0.0.1', o);
    ASSERT (lg->>'ok')::boolean AND (SELECT aprobado_por FROM ecai.parametros_estrategia WHERE clave = 'estrategia.frecuencia' AND version = 1) = 'Gustavo', 'aprobado con la identidad del usuario';
    ASSERT ecai.api(tk, cs, 'contenido_decidir', '{"contenido_id": 999999, "version": 1, "hash": "x", "decision": "aprobado"}', '10.0.0.1', o)->>'ok' = 'false', 'decisión inválida no rompe';
    ASSERT (SELECT count(*) FROM ecai.ui_eventos WHERE usuario = 'prueba.admin') >= 10, 'todo queda registrado';
    ASSERT NOT has_table_privilege('ecai_rw', 'ecai.ui_usuarios', 'SELECT'), 'la app no lee la tabla de usuarios';
    ASSERT NOT has_function_privilege('ecai_rw', 'ecai.ui_usuario_alta(text, text, text, text, boolean)', 'EXECUTE'), 'la app no da de alta usuarios';
    PERFORM ecai.api(tk, cs, 'cerrar_sesion', '{}', '10.0.0.1', o);
    ASSERT ecai.api(tk, cs, 'resumen', '{}', '10.0.0.1', o)->>'codigo' = 'sesion', 'sesión cerrada';
  END;
  RAISE NOTICE 'PASS 29 fase D interfaz';
  -- 30. Endurecimiento (025): usuarios de prueba, simultaneidad, cierre de sesiones
  DECLARE o text := 'https://ernst.app.n8n.cloud'; cod text; lg jsonb; tk text; cs text; real jsonb; prb jsonb; x jsonb;
  BEGIN
    cod := ecai.ui_usuario_alta('prueba.t30', 'Prueba', 'Prueba T30', 'administrador', true);
    PERFORM ecai.ui_activar('prueba.t30', cod, 'clave larga del test treinta', '10.3.0.1', o);
    lg := ecai.ui_login('prueba.t30', 'clave larga del test treinta', '10.3.0.1', o); tk := lg->>'token'; cs := lg->>'csrf';
    INSERT INTO ecai.aprobadores (persona, rol, alcance, alta_por) VALUES ('Prueba T30', 'aprobador', '{contenido}', 'test');
    real := ecai.contenido_version_guardar('{"tipo":"borrador","tema":"real t30","cuerpo":{"asunto":"r"},"creado_por":"redactor"}');
    prb := ecai.contenido_version_guardar('{"tipo":"borrador","tema":"prueba t30","cuerpo":{"asunto":"<script>alert(1)</script>"},"creado_por":"redactor"}');
    UPDATE ecai.contenidos SET lote = 'prueba_seguridad' WHERE id = (prb->>'contenido_id')::bigint;
    x := ecai.api(tk, cs, 'parametro_aprobar', '{"clave": "editorial.secciones", "version": 1}', '10.3.0.1', o); ASSERT x->>'codigo' = 'permiso', 'prueba no aprueba parámetros: ' || x::text || coalesce(lg::text,'');
    ASSERT ecai.api(tk, cs, 'parametro_proponer', '{"clave": "estrategia.frecuencia", "valor": {}}', '10.3.0.1', o)->>'codigo' = 'permiso', 'prueba no propone parámetros';
    ASSERT ecai.api(tk, cs, 'contenido_decidir', jsonb_build_object('contenido_id', real->>'contenido_id', 'version', 1, 'hash', real->>'hash', 'decision', 'aprobado'), '10.3.0.1', o)->>'codigo' = 'permiso', 'prueba no decide contenidos reales';
    BEGIN
      PERFORM ecai.contenido_decidir((real->>'contenido_id')::bigint, 1, real->>'hash', 'Prueba T30', 'aprobador', 'aprobado');
      RAISE EXCEPTION 'la función también debía frenar a la persona de prueba';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    BEGIN
      PERFORM ecai.contenido_decidir((prb->>'contenido_id')::bigint, 1, prb->>'hash', 'Gustavo', 'aprobador', 'aprobado');
      RAISE EXCEPTION 'un usuario real no debía decidir sobre el contenido de prueba';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    x := ecai.api(tk, cs, 'contenido_decidir', jsonb_build_object('contenido_id', prb->>'contenido_id', 'version', 1, 'hash', prb->>'hash', 'decision', 'aprobado'), '10.3.0.1', o);
    ASSERT (x->>'ok')::boolean, 'prueba decide sobre el contenido de prueba: ' || x::text;
    ASSERT ecai.api(tk, cs, 'contenido_decidir', jsonb_build_object('contenido_id', prb->>'contenido_id', 'version', 1, 'hash', prb->>'hash', 'decision', 'rechazado', 'comentario', 'x'), '10.3.0.1', o)->>'ok' = 'false', 'una sola decisión por versión';
    ASSERT (SELECT count(*) FROM ecai.aprobaciones WHERE objeto_id = prb->>'contenido_id') = 1, 'una aprobación registrada';
    UPDATE ecai.config SET valor = '1000' WHERE clave IN ('limite_costo_mensual_usd', 'limite_costo_ejecucion_usd');
    ASSERT (ecai.api(tk, cs, 'instruccion_preparar', '{"texto": "primera"}', '10.3.0.1', o)->>'ok')::boolean, 'primera interpretación';
    ASSERT ecai.api(tk, cs, 'instruccion_preparar', '{"texto": "segunda simultánea"}', '10.3.0.1', o)->>'codigo' = 'regla', 'una interpretación en curso por usuario';
    ASSERT (ecai.api(tk, cs, 'idea_crear', '{"texto": "x''); DROP TABLE ecai.ideas; --"}', '10.3.0.1', o)->>'ok')::boolean, 'texto con SQL se guarda literal';
    ASSERT to_regclass('ecai.ideas') IS NOT NULL, 'la tabla sigue';
    ASSERT NOT has_function_privilege('ecai_rw', 'ecai.api_base(text, text, text, jsonb, text, text)', 'EXECUTE'), 'la app no llama a la base sin controles';
    ASSERT NOT has_function_privilege('ecai_rw', 'ecai.ui_usuario_baja(text)', 'EXECUTE'), 'la app no da de baja usuarios';
    PERFORM ecai.ui_usuario_baja('prueba.t30');
    ASSERT ecai.api(tk, cs, 'resumen', '{}', '10.3.0.1', o)->>'codigo' = 'sesion', 'baja invalida la sesión';
    ASSERT (SELECT count(*) FROM ecai.ui_sesiones WHERE usuario = 'prueba.t30' AND cerrada_en IS NULL) = 0, 'sesiones cerradas';
    ASSERT (ecai.ui_login('prueba.t30', 'clave larga del test treinta', '10.3.0.1', o)->>'ok')::boolean = false, 'usuario dado de baja no entra';
  END;
  ASSERT ecai.ui_red('160.79.106.25') = ecai.ui_red('160.79.106.246'), 'misma red /24';
  ASSERT ecai.ui_red('160.79.106.25') <> ecai.ui_red('160.79.107.25'), 'otra red';
  RAISE NOTICE 'PASS 30 endurecimiento interfaz';
  -- 31. Diccionario de sinónimos, productos y profundidad por público (026)
  ASSERT (SELECT estado FROM ecai.parametros_estrategia WHERE clave = 'terminologia.sinonimos' ORDER BY version DESC LIMIT 1) = 'propuesto', 'diccionario queda propuesto';
  ASSERT ecai.consulta_expandir_diccionario('disyuntor bipolar') ILIKE '%interruptor diferencial%', 'disyuntor se amplía a diferencial';
  ASSERT ecai.consulta_expandir_diccionario('se cortó la luz') ILIKE '%apagón%', 'frase coloquial';
  BEGIN
    PERFORM ecai.parametro_validar('terminologia.sinonimos', '{"grupos": [{"termino": "x"}]}');
    RAISE EXCEPTION 'debió rechazar un grupo sin sinónimos';
  EXCEPTION WHEN check_violation THEN NULL;
  END;
  ASSERT (ecai.prompt_obtener('redactor.contenido')->>'sistema') LIKE '%evaluacion_productos%', 'redactor evalúa productos';
  ASSERT (ecai.prompt_obtener('redactor.contenido')->>'plantilla') LIKE '%"evaluacion_productos"%', 'esquema con evaluación de productos';
  ASSERT (ecai.encargo_contexto('{"seccion": "electro_aprende", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion"}', true)->'encargo'->>'profundidad')::int = 2
      OR NOT EXISTS (SELECT 1 FROM ecai.parametros_estrategia WHERE clave = 'editorial.publicos'), 'consumidores profundidad 2 por defecto';
  ASSERT (ecai.encargo_contexto('{"seccion": "electro_aprende", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion", "profundidad": 4}', true)->'encargo'->>'profundidad')::int = 4, 'el encargo puede pedir más';
  RAISE NOTICE 'PASS 31 diccionario, productos y profundidad';
END $$;

ROLLBACK;
