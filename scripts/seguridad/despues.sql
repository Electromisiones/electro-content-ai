SELECT jsonb_build_object(
 'parametros', (SELECT md5(string_agg(clave || ':' || version || ':' || estado, ',' ORDER BY clave, version)) FROM ecai.parametros_estrategia),
 'n_parametros', (SELECT count(*) FROM ecai.parametros_estrategia),
 'aprobaciones_reales', (SELECT count(*) FROM ecai.aprobaciones a WHERE NOT EXISTS (SELECT 1 FROM ecai.contenidos c WHERE c.id::text = a.objeto_id AND a.objeto_tipo = 'contenido' AND c.lote = 'prueba_seguridad')),
 'contenidos_reales', (SELECT md5(string_agg(id || ':' || estado, ',' ORDER BY id)) FROM ecai.contenidos WHERE lote IS DISTINCT FROM 'prueba_seguridad'),
 'modelos', (SELECT md5(string_agg(t::text, ',' ORDER BY t::text)) FROM ecai.modelos t),
 'config', (SELECT md5(string_agg(clave || '=' || valor::text, ',' ORDER BY clave)) FROM ecai.config),
 'gastado_etapa3_usd', ecai.presupuesto_estado(NULL)->'gastado_etapa3_usd',
 'consumo_filas', (SELECT count(*) FROM ecai.consumo_ia),
 'sesiones_prueba_abiertas', (SELECT count(*) FROM ecai.ui_sesiones s JOIN ecai.ui_usuarios u USING (usuario) WHERE u.es_prueba AND s.cerrada_en IS NULL),
 'usuarios_prueba_activos', (SELECT count(*) FROM ecai.ui_usuarios WHERE es_prueba AND activo),
 'aprobador_prueba_activo', (SELECT count(*) FROM ecai.aprobadores WHERE persona = 'Prueba Claude' AND activo),
 'eventos', (SELECT jsonb_object_agg(codigo, n) FROM (SELECT COALESCE(codigo, 'ok') codigo, count(*) n FROM ecai.ui_eventos WHERE en > now() - interval '40 minutes' GROUP BY 1) x),
 'costo_interpretaciones', (SELECT sum(costo_usd) FROM ecai.ui_instrucciones WHERE usuario LIKE 'prueba.%' AND creado_en > now() - interval '1 hour')) AS d
