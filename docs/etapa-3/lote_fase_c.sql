-- Lote de pruebas de efecto de la Fase C (modo prueba; nada se envía ni se publica).
DO $l$
DECLARE t text := 'Termomagnéticos y diferenciales: qué protege cada uno';
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.contenidos WHERE lote = 'fase_c_efecto') THEN RETURN; END IF;
  PERFORM ecai.parametro_proponer('editorial.creatividad',
    (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'editorial.creatividad' AND version = 1) || '{"por_defecto": 1}',
    'claude', 'Prueba de efecto Fase C: creatividad temporal 1 solo el 2027-01-15', 'estrategico', 'temporal', DATE '2027-01-15', DATE '2027-01-15');
  PERFORM ecai.parametro_proponer('editorial.profundidad',
    (SELECT valor FROM ecai.parametros_estrategia WHERE clave = 'editorial.profundidad' AND version = 1) || '{"por_defecto": 5}',
    'claude', 'Prueba de efecto Fase C: profundidad 5 solo para la campaña prueba_fase_c', 'estrategico', 'campana', NULL, NULL, 'prueba_fase_c');
  INSERT INTO ecai.contenidos (tipo, tema, publico, objetivo, dossier_id, requiere_revision_tecnica, motivo_revision_tecnica, modo_prueba, lote, encargo) VALUES
   ('borrador', t, 'electricistas_instaladores', 'educacion', 7, true, 'seguridad eléctrica', true, 'fase_c_efecto',
    '{"prueba": "A: Electro Aprende para electricistas (sección y público independientes)", "seccion": "electro_aprende", "publico": "electricistas_instaladores", "nivel": "profesional", "objetivo": "educacion", "intensidad_comercial": 0, "tema_de_riesgo": true}'),
   ('borrador', t, 'consumidor_final', 'educacion', 7, true, 'seguridad eléctrica', true, 'fase_c_efecto',
    '{"prueba": "B: Electro Aprende para consumidores (control de A)", "seccion": "electro_aprende", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion", "intensidad_comercial": 0, "tema_de_riesgo": true}'),
   ('borrador', t, 'consumidor_final', 'autoridad_tecnica', 7, true, 'seguridad eléctrica', true, 'fase_c_efecto',
    '{"prueba": "C: Electro Lab para consumidores con vinculación comercial 2 y productos de la copia en Neon", "seccion": "electro_lab", "publico": "consumidor_final", "nivel": "intermedio", "objetivo": "autoridad_tecnica", "intensidad_comercial": 2, "profundidad": 4, "tema_de_riesgo": true, "consulta_productos": "interruptor diferencial termomagnético"}'),
   ('borrador', t, 'electricistas_instaladores', 'inscripcion_capacitaciones', 7, true, 'seguridad eléctrica', true, 'fase_c_efecto',
    '{"prueba": "D: Preguntale al experto con objetivo inscripciones, parámetro temporal (creatividad 1) y de campaña (profundidad 5)", "seccion": "preguntale_al_experto", "publico": "electricistas_instaladores", "nivel": "profesional", "objetivo": "inscripcion_capacitaciones", "tema_de_riesgo": true, "fecha": "2027-01-15", "campana": "prueba_fase_c"}');
END $l$;
SELECT id, encargo->>'prueba' AS prueba, ecai.encargo_contexto(encargo, true)->'encargo' AS efectivo, ecai.encargo_contexto(encargo, true)->'avisos' AS avisos,
  ecai.encargo_contexto(encargo, true)->'extension' AS ext FROM ecai.contenidos WHERE lote = 'fase_c_efecto' ORDER BY id
