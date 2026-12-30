-- Preparación de las pruebas de seguridad (usuarios y contenido de prueba; nada real)
WITH cods AS (
  SELECT ecai.ui_usuario_alta('prueba.admin', 'Prueba administrador', 'Prueba Claude', 'administrador', true) AS admin,
         ecai.ui_usuario_alta('prueba.consulta', 'Prueba consulta', 'Prueba Consulta', 'consulta', true) AS consulta,
         ecai.ui_usuario_alta('prueba.bloqueo', 'Prueba bloqueo', 'Prueba Bloqueo', 'consulta', true) AS bloqueo,
         ecai.ui_usuario_alta('prueba.vencida', 'Prueba vencida', 'Prueba Vencida', 'consulta', true) AS vencida
), venc AS (
  UPDATE ecai.ui_usuarios SET activacion_vence = now() - interval '1 minute' WHERE usuario = 'prueba.vencida' RETURNING usuario
), apr AS (
  INSERT INTO ecai.aprobadores (persona, rol, alcance, alta_por)
  SELECT 'Prueba Claude', 'aprobador', '{contenido}', 'claude (pruebas de seguridad)'
  WHERE NOT EXISTS (SELECT 1 FROM ecai.aprobadores WHERE persona = 'Prueba Claude' AND rol = 'aprobador')
  RETURNING persona
), apr2 AS (
  UPDATE ecai.aprobadores SET activo = true WHERE persona = 'Prueba Claude' AND rol = 'aprobador' RETURNING persona
), cont AS (
  SELECT ecai.contenido_version_guardar(jsonb_build_object('tipo', 'borrador', 'tema', 'Prueba de seguridad <img src=x onerror="window.__xss=1">',
    'publico', 'consumidor_final', 'creado_por', 'claude (pruebas de seguridad)',
    'cuerpo', jsonb_build_object(
      'email', jsonb_build_object('asunto', 'Prueba <script>window.__xss=2</script>', 'vista_previa', '<img src=x onerror="window.__xss=3">',
        'cuerpo', E'Texto **normal**.\n\n<script>window.__xss=4</script>\n\n[enlace malicioso](javascript:window.__xss=5)\n\n[otro](https://ejemplo.com" onmouseover="window.__xss=6)\n\n| a | b |\n|---|---|\n| <img src=x onerror="window.__xss=7"> | x |',
        'llamado_a_la_accion', jsonb_build_object('tipo', 'leer_articulo', 'texto', '<b onclick="window.__xss=8">Leer</b>', 'destino', 'javascript:window.__xss=9')),
      'articulo', jsonb_build_object('titulo', '<svg onload="window.__xss=10">', 'cuerpo', E'# Título\n\n<iframe src="https://ejemplo.com"></iframe>'),
      'recursos_visuales', jsonb_build_array(jsonb_build_object('tipo', '<img src=x onerror="window.__xss=11">', 'descripcion', 'x', 'estado', 'pendiente_de_produccion')),
      'vinculaciones', jsonb_build_array(jsonb_build_object('tipo', 'documentacion', 'referencia', 'javascript:window.__xss=12', 'justificacion', '<img src=x onerror="window.__xss=13">')),
      'fuentes', jsonb_build_array(jsonb_build_object('editor', 'x', 'titulo', '<img src=x onerror="window.__xss=14">', 'url', 'javascript:window.__xss=15'))))) AS r
), marca AS (
  UPDATE ecai.contenidos SET lote = 'prueba_seguridad', encargo = '{"prueba": "seguridad de la interfaz"}'
   WHERE id = (SELECT (r->>'contenido_id')::bigint FROM cont) RETURNING id
)
SELECT jsonb_build_object('codigos', (SELECT to_jsonb(c) FROM cods c), 'vencida', (SELECT count(*) FROM venc),
  'contenido', (SELECT r FROM cont), 'marcado', (SELECT id FROM marca)) AS d
