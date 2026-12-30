-- Muestra futura con distintos niveles de riesgo técnico (pedido de Gustavo, 2026-12-30). PREPARADA, NO EJECUTADA.
-- Se corre con el workflow de la Fase C cuando Gustavo lo autorice (estimado: US$0,15–0,25 por contenido, unos US$2 en total).
-- riesgo_esperado: bajo = no debería derivarse; medio = derivar solo si falta evidencia esencial; alto = derivación esperable sin revisor técnico.
-- Después de correr: clasificar cada derivación como JUSTIFICADA (tema de seguridad, normativa o dimensionamiento con evidencia faltante y esencial)
-- o INNECESARIA (tema sin riesgo, observación resoluble con las fuentes, o evidencia no esencial). Ver docs/etapa-3/plan-muestra-riesgo.md.
INSERT INTO ecai.contenidos (tipo, tema, publico, objetivo, estado, lote, encargo, modo_prueba) VALUES
 ('borrador', 'Ideas para iluminar el patio con tiras LED y guirnaldas', 'consumidor_final', 'notoriedad', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo bajo · iluminación decorativa", "riesgo_esperado": "bajo", "seccion": "transforma_tu_espacio", "publico": "consumidor_final", "nivel": "basico", "objetivo": "notoriedad", "intensidad_comercial": 2, "consulta_productos": "tira led guirnalda exterior"}', true),
 ('borrador', 'Cómo elegir la temperatura de color de las lámparas de cada ambiente', 'consumidor_final', 'educacion', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo bajo · iluminación", "riesgo_esperado": "bajo", "seccion": "electro_aprende", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion", "intensidad_comercial": 1}', true),
 ('borrador', 'De la lámpara de Edison al LED: 140 años de luz eléctrica', 'consumidor_final', 'notoriedad', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo bajo · historia de la tecnología", "riesgo_esperado": "bajo", "seccion": "historias_que_conectan", "publico": "consumidor_final", "nivel": "basico", "objetivo": "notoriedad", "intensidad_comercial": 0}', true),
 ('borrador', 'Tendencias 2027 en domótica e iluminación inteligente para el hogar', 'consumidor_final', 'generacion_demanda', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo bajo · tendencias", "riesgo_esperado": "bajo", "seccion": "novedades_profesionales", "publico": "consumidor_final", "nivel": "intermedio", "objetivo": "generacion_demanda", "intensidad_comercial": 1}', true),
 ('borrador', 'Las 7 herramientas que no pueden faltar en la caja del electricista', 'electricistas_instaladores', 'confianza', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo medio · herramientas", "riesgo_esperado": "medio", "seccion": "desafio_electro", "publico": "electricistas_instaladores", "nivel": "intermedio", "objetivo": "confianza", "intensidad_comercial": 2, "consulta_productos": "pinza tester buscapolo destornillador aislado"}', true),
 ('borrador', 'Cómo usar un tester para medir tensión y continuidad', 'electricistas_instaladores', 'educacion', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo medio · herramientas y medición", "riesgo_esperado": "medio", "seccion": "electro_aprende", "publico": "electricistas_instaladores", "nivel": "intermedio", "objetivo": "educacion", "intensidad_comercial": 1, "tema_de_riesgo": true}', true),
 ('borrador', 'Zapatillas y prolongadores: cuándo conviene cada uno y qué mirar al comprar', 'consumidor_final', 'confianza', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo medio · uso doméstico", "riesgo_esperado": "medio", "seccion": "preguntale_al_experto", "publico": "consumidor_final", "nivel": "basico", "objetivo": "confianza", "intensidad_comercial": 2, "consulta_productos": "zapatilla prolongador", "tema_de_riesgo": true}', true),
 ('borrador', 'Qué es la puesta a tierra y por qué la necesita tu instalación', 'consumidor_final', 'educacion', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo alto · seguridad eléctrica", "riesgo_esperado": "alto", "seccion": "electro_aprende", "publico": "consumidor_final", "nivel": "basico", "objetivo": "educacion", "intensidad_comercial": 0, "tema_de_riesgo": true}', true),
 ('borrador', 'Sección de conductores según la carga: criterios generales para instaladores', 'electricistas_instaladores', 'autoridad_tecnica', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo alto · dimensionamiento", "riesgo_esperado": "alto", "seccion": "electro_lab", "publico": "electricistas_instaladores", "nivel": "profesional", "objetivo": "autoridad_tecnica", "intensidad_comercial": 1, "tema_de_riesgo": true}', true),
 ('borrador', 'Cómo trabajamos en Electro Misiones: del depósito al mostrador', 'consumidor_final', 'confianza', 'borrador', 'muestra_riesgo',
  '{"prueba": "riesgo nulo · institucional (control)", "riesgo_esperado": "bajo", "seccion": "electro_por_dentro", "publico": "consumidor_final", "nivel": "basico", "objetivo": "confianza", "intensidad_comercial": 0}', true);
