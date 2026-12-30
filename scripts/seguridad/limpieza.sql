WITH b AS (SELECT ecai.ui_usuario_baja(usuario) AS r FROM ecai.ui_usuarios WHERE es_prueba),
     a AS (UPDATE ecai.aprobadores SET activo = false WHERE persona = 'Prueba Claude' RETURNING persona),
     i AS (UPDATE ecai.ideas SET estado = 'descartada', detalle = detalle || '{"prueba_seguridad": true}' WHERE propuesta_por LIKE 'Prueba %' RETURNING id),
     n AS (UPDATE ecai.ui_instrucciones SET estado = 'descartada', actualizado_en = now() WHERE usuario LIKE 'prueba.%' AND estado <> 'descartada' RETURNING id)
SELECT jsonb_build_object('bajas', (SELECT jsonb_agg(r) FROM b), 'aprobador_inactivo', (SELECT count(*) FROM a), 'ideas_descartadas', (SELECT count(*) FROM i), 'instrucciones_descartadas', (SELECT count(*) FROM n)) AS d
