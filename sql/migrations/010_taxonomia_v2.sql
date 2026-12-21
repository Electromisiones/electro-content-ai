-- Electro Content AI · Migración 010 · Taxonomía v2 (aprobada por Gustavo el 2026-12-21 con 13 ajustes)
-- Propuesta aprobada: https://claude.ai/artifact/PAtr7bCkxCGdeKfMmbRsZi . La v1 (ecai.taxonomia, 63 códigos) queda intacta.
-- Solo usa datos guardados en Neon. Nada de PrestaShop. Los resultados de afinidad se leen como etiquetas y segmentos
-- de Mailchimp ya guardados en ecai.mc_estructura (lectura; los workflows de afinidad no se tocan ni se ejecutan).
-- Sin llaves dobles literales: las variables del prompt se arman con chr() (ADR-004).
BEGIN;

-- 1. Taxonomía v2: 13 dimensiones, jerárquica en categoría. Todas tienen "desconocido" y "no_aplica" (ajuste 9 de la propuesta).
CREATE TABLE IF NOT EXISTS ecai.taxonomia_v2 (
  dimension   text NOT NULL CHECK (dimension IN ('categoria','seccion','objetivo','tipo_contenido','formato','nivel_tecnico',
                'perfil','ciclo_vida','comportamiento','mecanismo','alcance','canal','ocasion')),
  codigo      text NOT NULL,
  padre       text,
  nivel       smallint NOT NULL DEFAULT 1,
  etiqueta    text NOT NULL,
  descripcion text,
  bloque      text CHECK (bloque IN ('educacion','comunidad','comercial')),   -- solo secciones: bloque de la mezcla 50/20/30
  aplica_a    text NOT NULL DEFAULT 'campana' CHECK (aplica_a IN ('campana','contacto','ambos')),
  estado      text NOT NULL DEFAULT 'activo' CHECK (estado IN ('activo','a_validar_surtido','retirado')),
  orden       integer NOT NULL DEFAULT 0,
  PRIMARY KEY (dimension, codigo)
);

INSERT INTO ecai.taxonomia_v2 (dimension, codigo, padre, nivel, etiqueta, descripcion, estado, orden) VALUES
 -- Categorías nivel 1
 ('categoria','electricidad',NULL,1,'Electricidad','material eléctrico para instalaciones','activo',100),
 ('categoria','iluminacion',NULL,1,'Iluminación',NULL,'activo',200),
 ('categoria','energia_renovable',NULL,1,'Energía renovable',NULL,'activo',300),
 ('categoria','climatizacion',NULL,1,'Climatización',NULL,'activo',400),
 ('categoria','herramientas',NULL,1,'Herramientas',NULL,'activo',500),
 ('categoria','seguridad',NULL,1,'Seguridad',NULL,'activo',600),
 ('categoria','tecnologia',NULL,1,'Tecnología',NULL,'activo',700),
 ('categoria','hogar',NULL,1,'Hogar',NULL,'activo',800),
 ('categoria','movilidad',NULL,1,'Movilidad',NULL,'activo',900),
 ('categoria','transversal',NULL,1,'Transversal','sin categoría única','activo',1000),
 -- Electricidad (14)
 ('categoria','electricidad.proteccion','electricidad',2,'Protección','termomagnéticas, diferenciales, disyuntores, protectores de tensión, descargadores','activo',101),
 ('categoria','electricidad.conductores','electricidad',2,'Conductores','cables, cordones, unipolares, taller','activo',102),
 ('categoria','electricidad.canalizacion','electricidad',2,'Canalización','caños, cajas, bandejas, cablecanal, corrugados','activo',103),
 ('categoria','electricidad.tableros','electricidad',2,'Tableros','gabinetes, riel DIN, tableros armados','activo',104),
 ('categoria','electricidad.tomas_llaves','electricidad',2,'Tomas y llaves','módulos, bastidores, tomacorrientes, interruptores de pared','activo',105),
 ('categoria','electricidad.conexiones','electricidad',2,'Conexiones','borneras, terminales, cintas, precintos','activo',106),
 ('categoria','electricidad.automatizacion','electricidad',2,'Automatización industrial','contactores, relés, temporizadores, guardamotores','activo',107),
 ('categoria','electricidad.domotica','electricidad',2,'Domótica','hogar inteligente: llaves, enchufes, sensores y controles wifi o zigbee, automatización residencial','a_validar_surtido',108),
 ('categoria','electricidad.medicion','electricidad',2,'Medición','multímetros, pinzas amperométricas, detectores de tensión','activo',109),
 ('categoria','electricidad.puesta_tierra','electricidad',2,'Puesta a tierra','jabalinas, morsetos, cajas de inspección','activo',110),
 ('categoria','electricidad.respaldo','electricidad',2,'Respaldo de energía','UPS, estabilizadores, grupos electrógenos','activo',111),
 ('categoria','electricidad.motores_bombas','electricidad',2,'Motores y bombas','motores eléctricos, bombas de agua, variadores','activo',112),
 ('categoria','electricidad.media_tension','electricidad',2,'Media tensión','seccionadores, fusibles y accesorios de media tensión, transformadores, celdas','a_validar_surtido',113),
 ('categoria','electricidad.general','electricidad',2,'Electricidad general','material eléctrico sin subcategoría clara','activo',114),
 -- Iluminación (9)
 ('categoria','iluminacion.lamparas','iluminacion',2,'Lámparas','lámparas LED y tubos','activo',201),
 ('categoria','iluminacion.interior','iluminacion',2,'Iluminación interior','plafones, colgantes, spots, lámparas de pie','activo',202),
 ('categoria','iluminacion.exterior','iluminacion',2,'Iluminación exterior residencial','reflectores, apliques y faroles de casa o jardín','activo',203),
 ('categoria','iluminacion.industrial','iluminacion',2,'Iluminación industrial','campanas LED, high bay, luminarias para galpones y depósitos','a_validar_surtido',204),
 ('categoria','iluminacion.publica','iluminacion',2,'Alumbrado público','luminarias viales, columnas, alumbrado de calles y plazas','a_validar_surtido',205),
 ('categoria','iluminacion.tiras_perfiles','iluminacion',2,'Tiras y perfiles','tiras LED, perfiles de aluminio, fuentes','activo',206),
 ('categoria','iluminacion.emergencia','iluminacion',2,'Luces de emergencia',NULL,'activo',207),
 ('categoria','iluminacion.control','iluminacion',2,'Control de iluminación','dimmers, sensores de movimiento, fotocélulas','activo',208),
 ('categoria','iluminacion.general','iluminacion',2,'Iluminación general',NULL,'activo',209),
 -- Energía renovable (4)
 ('categoria','energia_renovable.paneles','energia_renovable',2,'Paneles solares',NULL,'activo',301),
 ('categoria','energia_renovable.inversores_baterias','energia_renovable',2,'Inversores y baterías',NULL,'activo',302),
 ('categoria','energia_renovable.termotanques_solares','energia_renovable',2,'Termotanques solares',NULL,'activo',303),
 ('categoria','energia_renovable.general','energia_renovable',2,'Energía renovable general',NULL,'activo',304),
 -- Climatización (4)
 ('categoria','climatizacion.aire_acondicionado','climatizacion',2,'Aire acondicionado',NULL,'activo',401),
 ('categoria','climatizacion.ventilacion','climatizacion',2,'Ventilación','ventiladores, extractores','activo',402),
 ('categoria','climatizacion.calefaccion','climatizacion',2,'Calefacción','estufas, calefactores, radiadores','activo',403),
 ('categoria','climatizacion.general','climatizacion',2,'Climatización general',NULL,'activo',404),
 -- Herramientas (4)
 ('categoria','herramientas.electricas','herramientas',2,'Herramientas eléctricas','taladros, amoladoras, rotomartillos','activo',501),
 ('categoria','herramientas.manuales','herramientas',2,'Herramientas manuales',NULL,'activo',502),
 ('categoria','herramientas.accesorios','herramientas',2,'Accesorios de herramientas','mechas, discos, puntas','activo',503),
 ('categoria','herramientas.general','herramientas',2,'Herramientas general',NULL,'activo',504),
 -- Seguridad (4)
 ('categoria','seguridad.camaras','seguridad',2,'Cámaras',NULL,'activo',601),
 ('categoria','seguridad.alarmas','seguridad',2,'Alarmas',NULL,'activo',602),
 ('categoria','seguridad.cerraduras_porteros','seguridad',2,'Cerraduras y porteros',NULL,'activo',603),
 ('categoria','seguridad.general','seguridad',2,'Seguridad general',NULL,'activo',604),
 -- Tecnología (4)
 ('categoria','tecnologia.celulares','tecnologia',2,'Celulares',NULL,'activo',701),
 ('categoria','tecnologia.informatica','tecnologia',2,'Informática','notebooks, tablets, accesorios','activo',702),
 ('categoria','tecnologia.audio_video','tecnologia',2,'Audio y video','televisores, parlantes, auriculares','activo',703),
 ('categoria','tecnologia.general','tecnologia',2,'Tecnología general','smartwatches y otros','activo',704),
 -- Hogar (6)
 ('categoria','hogar.grandes_electrodomesticos','hogar',2,'Grandes electrodomésticos','heladeras, lavarropas, cocinas','activo',801),
 ('categoria','hogar.pequenos_electrodomesticos','hogar',2,'Pequeños electrodomésticos','pavas, freidoras, aspiradoras','activo',802),
 ('categoria','hogar.agua_termotanques','hogar',2,'Agua caliente','termotanques y calefones eléctricos o a gas','activo',803),
 ('categoria','hogar.jardin_exterior','hogar',2,'Jardín y exterior',NULL,'activo',804),
 ('categoria','hogar.bazar','hogar',2,'Bazar',NULL,'activo',805),
 ('categoria','hogar.general','hogar',2,'Hogar general',NULL,'activo',806),
 -- Movilidad (3)
 ('categoria','movilidad.bicicletas','movilidad',2,'Bicicletas',NULL,'activo',901),
 ('categoria','movilidad.electrica','movilidad',2,'Movilidad eléctrica','monopatines y motos eléctricas','activo',902),
 ('categoria','movilidad.general','movilidad',2,'Movilidad general',NULL,'activo',903),
 -- Transversal (2)
 ('categoria','transversal.multicategoria','transversal',2,'Varias categorías','ninguna categoría domina','activo',1001),
 ('categoria','transversal.sin_producto','transversal',2,'Sin producto','mensaje sin productos','activo',1002)
ON CONFLICT (dimension, codigo) DO NOTHING;

-- Secciones editoriales (9) con su bloque de la mezcla.
INSERT INTO ecai.taxonomia_v2 (dimension, codigo, etiqueta, descripcion, bloque, orden) VALUES
 ('seccion','electro_aprende','Electro Aprende','enseña conceptos, uso seguro o buenas prácticas','educacion',1),
 ('seccion','electro_lab','Electro Lab','prueba o análisis de productos con datos reales','educacion',2),
 ('seccion','preguntale_al_experto','Preguntale al experto','responde dudas técnicas concretas','educacion',3),
 ('seccion','transforma_tu_espacio','Transformá tu espacio','ideas y proyectos para el hogar o el local','educacion',4),
 ('seccion','novedades_profesionales','Novedades para profesionales','lanzamientos, normativa y capacitaciones para el profesional','educacion',5),
 ('seccion','historias_que_conectan','Historias que conectan','historias reales de clientes o de la comunidad','comunidad',6),
 ('seccion','electro_por_dentro','Electro por dentro','la empresa, su equipo y su forma de trabajar','comunidad',7),
 ('seccion','desafio_electro','Desafío Electro','desafíos, concursos o participación de la comunidad','comunidad',8),
 ('seccion','beneficios_electro','Beneficios Electro','ofertas, financiación y beneficios comerciales','comercial',9)
ON CONFLICT (dimension, codigo) DO NOTHING;

INSERT INTO ecai.taxonomia_v2 (dimension, codigo, etiqueta, descripcion, aplica_a, orden) VALUES
 -- Objetivo estratégico (8; conversión y retención aprobados en el ajuste 3)
 ('objetivo','autoridad_tecnica','Autoridad técnica','posicionar a Electro como referente técnico','campana',1),
 ('objetivo','educacion','Educación','enseñar algo útil','campana',2),
 ('objetivo','comunidad','Comunidad','generar participación y pertenencia','campana',3),
 ('objetivo','confianza','Confianza','mostrar quiénes somos, respaldo y servicio','campana',4),
 ('objetivo','notoriedad','Notoriedad','dar a conocer la marca o una línea','campana',5),
 ('objetivo','generacion_demanda','Generación de demanda','despertar interés o consultas sin venta inmediata','campana',6),
 ('objetivo','conversion','Conversión','venta directa o liquidación','campana',7),
 ('objetivo','retencion','Retención','fidelizar, recuperar inactivos o mantener el permiso','campana',8),
 -- Tipo de contenido (recuperado como dimensión independiente, ajuste 11)
 ('tipo_contenido','promocional','Promocional','el mensaje central es una oferta','campana',1),
 ('tipo_contenido','novedad_producto','Novedad de producto','presenta productos o líneas nuevas','campana',2),
 ('tipo_contenido','educativo','Educativo','enseña o explica','campana',3),
 ('tipo_contenido','inspiracional','Inspiracional','ideas, ambientes, usos','campana',4),
 ('tipo_contenido','evento','Evento','capacitación, charla, feria o evento','campana',5),
 ('tipo_contenido','comunitario','Comunitario','participación, historias, concursos','campana',6),
 ('tipo_contenido','institucional','Institucional','empresa, servicio, horarios, comunicados','campana',7),
 ('tipo_contenido','servicio_relacional','Servicio o relación','carrito, recordatorio, permiso, bienvenida','campana',8),
 -- Formato (14)
 ('formato','tutorial','Tutorial','paso a paso','campana',1),
 ('formato','guia_compra','Guía de compra','cómo elegir','campana',2),
 ('formato','comparativa','Comparativa','compara opciones con criterios','campana',3),
 ('formato','preguntas_frecuentes','Preguntas frecuentes',NULL,'campana',4),
 ('formato','explicacion_tecnica','Explicación técnica','normativa, conceptos','campana',5),
 ('formato','prueba_producto','Prueba de producto','solo si el correo muestra una prueba real','campana',6),
 ('formato','caso_practico','Caso práctico','solo si describe un caso real','campana',7),
 ('formato','entrevista','Entrevista','solo si hay una persona real entrevistada','campana',8),
 ('formato','historia','Historia','solo si cuenta una historia real','campana',9),
 ('formato','lanzamiento','Lanzamiento',NULL,'campana',10),
 ('formato','evento_capacitacion','Evento o capacitación',NULL,'campana',11),
 ('formato','catalogo_ofertas','Catálogo de ofertas','varios productos con precio u oferta','campana',12),
 ('formato','producto_destacado','Producto destacado','uno o pocos productos protagonistas','campana',13),
 ('formato','anuncio_simple','Anuncio simple','mensaje corto sin desarrollo','campana',14),
 -- Nivel de conocimiento técnico del contenido (ajuste 10)
 ('nivel_tecnico','basico','Básico','sin términos técnicos; cualquier persona lo entiende','campana',1),
 ('nivel_tecnico','intermedio','Intermedio','algún dato técnico explicado (potencia, IP, consumo)','campana',2),
 ('nivel_tecnico','profesional','Profesional','supone oficio: especificaciones, instalación, normativa usual','campana',3),
 ('nivel_tecnico','especializado','Especializado','cálculo, normativa detallada, media tensión o industria','campana',4),
 -- Perfil del cliente (ajuste 4: electricista, instalador y contratista separados)
 ('perfil','electricista','Electricista','matriculado o de oficio','ambos',1),
 ('perfil','instalador','Instalador','instalador de sistemas: cámaras, aire, solar, redes','ambos',2),
 ('perfil','contratista_obra','Contratista u obra','constructoras, contratistas, obras','ambos',3),
 ('perfil','profesional_sin_distinguir','Profesional sin distinguir','profesional cuando el dato no alcanza para separar electricista, instalador o contratista','ambos',4),
 ('perfil','empresa_institucion','Empresa o institución',NULL,'ambos',5),
 ('perfil','consumidor_hogar','Consumidor hogar','compra para su casa','ambos',6),
 ('perfil','consumidor_proyecto','Consumidor con proyecto','hacelo vos, reformas','ambos',7),
 ('perfil','comercio_revendedor','Comercio revendedor','ferreterías, casas de electricidad','ambos',8),
 ('perfil','audiencia_general','Audiencia general','mensaje sin un perfil particular','campana',9),
 ('perfil','interno_prueba','Interno o prueba','empleados o envíos de prueba','ambos',10),
 -- Ciclo de vida
 ('ciclo_vida','suscriptor_nuevo','Suscriptor nuevo',NULL,'ambos',1),
 ('ciclo_vida','prospecto_sin_compra','Prospecto sin compra',NULL,'ambos',2),
 ('ciclo_vida','cliente','Cliente','compró alguna vez, sin más detalle','ambos',3),
 ('ciclo_vida','primer_comprador','Primer comprador',NULL,'ambos',4),
 ('ciclo_vida','cliente_recurrente','Cliente recurrente',NULL,'ambos',5),
 ('ciclo_vida','cliente_en_riesgo','Cliente en riesgo','sin compras hace más de 180 días (regla de afinidad)','ambos',6),
 ('ciclo_vida','cliente_inactivo','Cliente inactivo o perdido','sin compras hace más de 365 días o sin interacción','ambos',7),
 ('ciclo_vida','reactivado','Reactivado',NULL,'ambos',8),
 -- Comportamiento comercial (ajuste 6). Solo declarado por segmento o etiqueta; la IA no lo inventa.
 ('comportamiento','carrito_abandonado','Carrito abandonado',NULL,'ambos',1),
 ('comportamiento','comprador_categoria','Comprador de una categoría',NULL,'ambos',2),
 ('comportamiento','navegacion_categoria','Navegó una categoría',NULL,'ambos',3),
 ('comportamiento','afinidad_categoria','Afinidad por categoría','etiquetas Afinidad o Rubro','ambos',4),
 ('comportamiento','afinidad_marca','Afinidad por marca',NULL,'ambos',5),
 ('comportamiento','sensible_promocion','Sensible a promociones','compró o se registró en Hot Sale, Cyber o Black Friday','ambos',6),
 ('comportamiento','alto_valor','Alto valor','VIP','ambos',7),
 ('comportamiento','frecuencia_compra_alta','Frecuencia de compra alta',NULL,'ambos',8),
 ('comportamiento','frecuencia_compra_baja','Frecuencia de compra baja',NULL,'ambos',9),
 ('comportamiento','comprador_estacional','Comprador estacional',NULL,'ambos',10),
 ('comportamiento','interaccion_alta','Interacción alta','abre o hace clic seguido','ambos',11),
 ('comportamiento','interaccion_baja','Interacción baja','no abre ni hace clic, rebotes','ambos',12),
 ('comportamiento','interes_contenido_tecnico','Interés en contenido técnico','hace clic en contenido técnico o se anota en capacitaciones','ambos',13),
 ('comportamiento','interes_novedades','Interés en novedades','hace clic en lanzamientos y novedades','ambos',14),
 -- Mecanismos comerciales (varios por campaña)
 ('mecanismo','descuento_porcentaje','Descuento en porcentaje',NULL,'campana',1),
 ('mecanismo','descuento_monto','Descuento en monto',NULL,'campana',2),
 ('mecanismo','cuotas_sin_interes','Cuotas sin interés',NULL,'campana',3),
 ('mecanismo','envio_gratis','Envío gratis',NULL,'campana',4),
 ('mecanismo','regalo_bonificacion','Regalo o bonificación',NULL,'campana',5),
 ('mecanismo','combo_pack','Combo o pack',NULL,'campana',6),
 ('mecanismo','cupon_codigo','Cupón o código',NULL,'campana',7),
 ('mecanismo','oferta_tiempo_limitado','Oferta por tiempo limitado',NULL,'campana',8),
 ('mecanismo','plan_canje','Plan canje',NULL,'campana',9),
 ('mecanismo','financiacion_bancaria','Promoción bancaria o billetera',NULL,'campana',10),
 ('mecanismo','sorteo','Sorteo o concurso',NULL,'campana',11),
 -- Alcance geográfico (ajuste 7: el detalle de provincias, localidades y sucursales va aparte)
 ('alcance','nacional','Nacional','envío o interés en todo el país','campana',1),
 ('alcance','regional_nea','Regional NEA',NULL,'campana',2),
 ('alcance','provincial','Provincial','una o más provincias','campana',3),
 ('alcance','local','Local','una ciudad o sucursal','campana',4),
 ('alcance','online_sin_restriccion','Online sin restricción','venta online sin mención geográfica','campana',5),
 -- Canal comercial (ajuste 7: registrado por separado)
 ('canal','tienda_online','Tienda online',NULL,'campana',1),
 ('canal','sucursal_fisica','Sucursal física',NULL,'campana',2),
 ('canal','whatsapp','WhatsApp',NULL,'campana',3),
 ('canal','telefono','Teléfono',NULL,'campana',4),
 ('canal','vendedor_b2b','Vendedor o cuenta empresa',NULL,'campana',5),
 -- Ocasión (igual que v1; "ninguna" pasa a no_aplica)
 ('ocasion','navidad','Navidad',NULL,'campana',1), ('ocasion','fin_de_anio','Fin de año y Reyes',NULL,'campana',2),
 ('ocasion','black_friday','Black Friday',NULL,'campana',3), ('ocasion','cyber_monday','Cyber Monday',NULL,'campana',4),
 ('ocasion','hot_sale','Hot Sale',NULL,'campana',5), ('ocasion','dia_del_padre','Día del Padre',NULL,'campana',6),
 ('ocasion','dia_de_la_madre','Día de la Madre',NULL,'campana',7), ('ocasion','dia_del_nino','Día del Niño',NULL,'campana',8),
 ('ocasion','vuelta_al_cole','Vuelta al cole',NULL,'campana',9), ('ocasion','aniversario','Aniversario de la tienda',NULL,'campana',10),
 ('ocasion','temporada_calor','Temporada de calor',NULL,'campana',11), ('ocasion','temporada_frio','Temporada de frío',NULL,'campana',12),
 ('ocasion','otra_fecha','Otra fecha comercial',NULL,'campana',13)
ON CONFLICT (dimension, codigo) DO NOTHING;

-- desconocido y no_aplica en todas las dimensiones.
INSERT INTO ecai.taxonomia_v2 (dimension, codigo, nivel, etiqueta, descripcion, aplica_a, orden)
SELECT d, c, 0, e, x, 'ambos', o
FROM unnest(ARRAY['categoria','seccion','objetivo','tipo_contenido','formato','nivel_tecnico','perfil','ciclo_vida','comportamiento','mecanismo','alcance','canal','ocasion']) d,
     (VALUES ('desconocido','Desconocido','corresponde pero el texto no alcanza para decidir',9998),
             ('no_aplica','No aplica','la dimensión no corresponde a esta campaña',9999)) v(c, e, x, o)
ON CONFLICT (dimension, codigo) DO NOTHING;

-- Un código vale si existe y no está retirado. Las categorías válidas son las de nivel 2 o los códigos especiales.
CREATE OR REPLACE FUNCTION ecai.tax2_valida(p_dimension text, p_codigo text) RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT EXISTS (SELECT 1 FROM ecai.taxonomia_v2 WHERE dimension = p_dimension AND codigo = p_codigo AND estado <> 'retirado'
                 AND (dimension <> 'categoria' OR nivel <> 1));
$$;

-- Normaliza un valor: vacío → desconocido; categoría de nivel 1 → su ".general"; inválido → null (se registra en validación).
CREATE OR REPLACE FUNCTION ecai.tax2_normalizar(p_dimension text, p_valor text) RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT CASE
    WHEN p_valor IS NULL OR btrim(p_valor) = '' OR lower(p_valor) = 'null' THEN 'desconocido'
    WHEN ecai.tax2_valida(p_dimension, lower(btrim(p_valor))) THEN lower(btrim(p_valor))
    WHEN p_dimension = 'categoria' AND ecai.tax2_valida('categoria', lower(btrim(p_valor)) || '.general') THEN lower(btrim(p_valor)) || '.general'
    WHEN p_dimension = 'ocasion' AND lower(btrim(p_valor)) = 'ninguna' THEN 'no_aplica'
    ELSE NULL END;
$$;

-- Normaliza una lista: quita inválidos (los devuelve aparte), repetidos y "no_aplica"/"desconocido" si hay otros valores.
CREATE OR REPLACE FUNCTION ecai.tax2_normalizar_lista(p_dimension text, p_valores jsonb, p_excluir text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE v text; n text; ok text[] := '{}'; malos text[] := '{}';
BEGIN
  FOR v IN SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(p_valores) = 'array' THEN p_valores
                                                 WHEN jsonb_typeof(p_valores) = 'string' THEN jsonb_build_array(p_valores) ELSE '[]' END) LOOP
    n := ecai.tax2_normalizar(p_dimension, v);
    IF n IS NULL THEN malos := malos || v;
    ELSIF n IS DISTINCT FROM p_excluir AND NOT n = ANY (ok) THEN ok := ok || n; END IF;
  END LOOP;
  IF array_length(ok, 1) > 1 THEN ok := array_remove(array_remove(ok, 'no_aplica'), 'desconocido'); END IF;
  RETURN jsonb_build_object('ok', to_jsonb(ok), 'invalidos', to_jsonb(malos));
END $$;

-- 2. Equivalencias v1 → v2 (ajuste 13). tipo: directa, parcial (el código v2 es más amplio o más fino) o
--    requiere_reclasificacion (la v1 no alcanza para decidir el código v2).
CREATE TABLE IF NOT EXISTS ecai.taxonomia_equivalencias (
  dimension_v1 text NOT NULL,
  codigo_v1    text NOT NULL,
  dimension_v2 text NOT NULL,
  codigo_v2    text NOT NULL,
  tipo         text NOT NULL CHECK (tipo IN ('directa','parcial','requiere_reclasificacion')),
  nota         text,
  PRIMARY KEY (dimension_v1, codigo_v1, dimension_v2)
);

INSERT INTO ecai.taxonomia_equivalencias (dimension_v1, codigo_v1, dimension_v2, codigo_v2, tipo, nota) VALUES
 ('categoria','iluminacion','categoria','iluminacion.general','parcial','reclasificar a subcategoría'),
 ('categoria','material_electrico','categoria','electricidad.general','parcial','reclasificar a subcategoría (protección, conductores, etc.)'),
 ('categoria','climatizacion','categoria','climatizacion.general','parcial',NULL),
 ('categoria','electrodomesticos','categoria','hogar.general','parcial','grandes, pequeños o agua caliente'),
 ('categoria','herramientas','categoria','herramientas.general','parcial',NULL),
 ('categoria','tecnologia','categoria','tecnologia.general','parcial','el hogar inteligente pasa a electricidad.domotica'),
 ('categoria','audio_video','categoria','tecnologia.audio_video','directa',NULL),
 ('categoria','seguridad','categoria','seguridad.general','parcial',NULL),
 ('categoria','movilidad','categoria','movilidad.general','parcial',NULL),
 ('categoria','hogar_jardin','categoria','hogar.jardin_exterior','parcial','las bombas de agua pasan a electricidad.motores_bombas'),
 ('categoria','energia_solar','categoria','energia_renovable.general','parcial',NULL),
 ('categoria','multicategoria','categoria','transversal.multicategoria','directa',NULL),
 ('categoria','sin_producto','categoria','transversal.sin_producto','directa',NULL),
 ('categoria','desconocido','categoria','desconocido','directa',NULL),
 ('tipo_contenido','promocion_descuento','tipo_contenido','promocional','parcial','el descuento pasa a mecanismo'),
 ('tipo_contenido','financiacion_cuotas','tipo_contenido','promocional','parcial','las cuotas pasan a mecanismo'),
 ('tipo_contenido','lanzamiento_novedad','tipo_contenido','novedad_producto','directa',NULL),
 ('tipo_contenido','contenido_educativo','tipo_contenido','educativo','directa',NULL),
 ('tipo_contenido','evento_capacitacion','tipo_contenido','evento','directa','formato evento_capacitacion'),
 ('tipo_contenido','sorteo_concurso','tipo_contenido','comunitario','requiere_reclasificacion','puede ser promocional con mecanismo sorteo'),
 ('tipo_contenido','reactivacion_permiso','tipo_contenido','servicio_relacional','directa',NULL),
 ('tipo_contenido','institucional','tipo_contenido','institucional','directa',NULL),
 ('tipo_contenido','recordatorio','tipo_contenido','servicio_relacional','directa',NULL),
 ('tipo_contenido','desconocido','tipo_contenido','desconocido','directa',NULL),
 ('objetivo','venta_directa','objetivo','conversion','directa',NULL),
 ('objetivo','liquidacion','objetivo','conversion','parcial',NULL),
 ('objetivo','captacion_trafico','objetivo','generacion_demanda','parcial',NULL),
 ('objetivo','fidelizacion','objetivo','retencion','directa',NULL),
 ('objetivo','reactivacion','objetivo','retencion','directa',NULL),
 ('objetivo','generacion_leads','objetivo','generacion_demanda','directa',NULL),
 ('objetivo','permiso_suscripcion','objetivo','retencion','parcial',NULL),
 ('objetivo','institucional','objetivo','confianza','requiere_reclasificacion','confianza o notoriedad'),
 ('formato','catalogo_multiproducto','formato','catalogo_ofertas','directa',NULL),
 ('formato','producto_destacado','formato','producto_destacado','directa',NULL),
 ('formato','oferta_unica','formato','producto_destacado','parcial',NULL),
 ('formato','contenido_editorial','formato','desconocido','requiere_reclasificacion','tutorial, guía, comparativa, explicación, etc.'),
 ('formato','anuncio_simple','formato','anuncio_simple','directa',NULL),
 ('formato','desconocido','formato','desconocido','directa',NULL),
 ('publico','toda_la_audiencia','perfil','audiencia_general','directa',NULL),
 ('publico','consumidor_final','perfil','consumidor_hogar','parcial','hogar o proyecto'),
 ('publico','profesional_electricista','perfil','profesional_sin_distinguir','requiere_reclasificacion','electricista, instalador o contratista'),
 ('publico','empresas','perfil','empresa_institucion','directa',NULL),
 ('publico','clientes_recurrentes','ciclo_vida','cliente_recurrente','parcial',NULL),
 ('publico','clientes_inactivos','ciclo_vida','cliente_inactivo','parcial','también comportamiento interaccion_baja'),
 ('publico','nuevos_suscriptos','ciclo_vida','suscriptor_nuevo','directa',NULL),
 ('publico','carrito_abandonado','comportamiento','carrito_abandonado','directa',NULL),
 ('publico','interesados_categoria','comportamiento','afinidad_categoria','directa',NULL),
 ('publico','prueba_interna','perfil','interno_prueba','directa',NULL),
 ('publico','desconocido','perfil','desconocido','directa',NULL)
ON CONFLICT DO NOTHING;
INSERT INTO ecai.taxonomia_equivalencias (dimension_v1, codigo_v1, dimension_v2, codigo_v2, tipo)
SELECT 'ocasion', codigo, 'ocasion', CASE WHEN codigo = 'ninguna' THEN 'no_aplica' ELSE codigo END, 'directa'
FROM ecai.taxonomia WHERE dimension = 'ocasion'
ON CONFLICT DO NOTHING;

-- 3. Estrategia: mezcla 50/20/30 como hipótesis configurable (ajuste 12).
INSERT INTO ecai.config (clave, valor, descripcion) VALUES
 ('estrategia.mezcla_objetivo', '{"educacion": 0.5, "comunidad": 0.2, "comercial": 0.3, "estado": "hipotesis", "tolerancia_puntos": 10}',
  'Mezcla editorial objetivo por bloque de secciones. Es una hipótesis estratégica: se ajusta con resultados y aprobación de Gustavo.'),
 ('marcas.resumen_semanal', '{"dia": "lunes", "estado": "pendiente_de_activar"}',
  'Las marcas nuevas que propone la IA quedan como propuestas y se aprueban con un resumen semanal (ajuste 8).')
ON CONFLICT (clave) DO NOTHING;

-- 4. Marcas normalizadas (ajuste 8): lista inicial aprobada; las nuevas entran como propuesta.
CREATE TABLE IF NOT EXISTS ecai.marcas (
  codigo         text PRIMARY KEY,
  nombre         text NOT NULL,
  alias          text[] NOT NULL DEFAULT '{}',
  estado         text NOT NULL DEFAULT 'propuesta' CHECK (estado IN ('aprobada','propuesta','rechazada')),
  origen         text NOT NULL,
  campanas       text[] NOT NULL DEFAULT '{}',
  propuesta_en   timestamptz NOT NULL DEFAULT now(),
  resuelta_en    timestamptz
);

CREATE OR REPLACE FUNCTION ecai.slug(p text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$
  SELECT btrim(regexp_replace(translate(lower(COALESCE(p, '')), 'áéíóúüñ', 'aeiouun'), '[^a-z0-9]+', '_', 'g'), '_');
$$;

INSERT INTO ecai.marcas (codigo, nombre, alias, estado, origen) VALUES
 ('schneider_electric','Schneider Electric',ARRAY['schneider','schneider electric'],'aprobada','catalogo_neon'),
 ('weg','WEG',ARRAY['weg'],'aprobada','catalogo_neon'),
 ('steck','Steck',ARRAY['steck'],'aprobada','catalogo_neon'),
 ('chint','Chint',ARRAY['chint'],'aprobada','catalogo_neon'),
 ('jeluz','Jeluz',ARRAY['jeluz'],'aprobada','catalogo_neon'),
 ('genrod','Genrod',ARRAY['genrod'],'aprobada','catalogo_neon'),
 ('sica','Sica',ARRAY['sica'],'aprobada','catalogo_neon'),
 ('bosch','Bosch',ARRAY['bosch'],'aprobada','lista_inicial_v2'),
 ('ezviz','EZVIZ',ARRAY['ezviz'],'aprobada','lista_inicial_v2'),
 ('rca','RCA',ARRAY['rca'],'aprobada','lista_inicial_v2'),
 ('liliana','Liliana',ARRAY['liliana'],'aprobada','lista_inicial_v2'),
 ('drean','Drean',ARRAY['drean'],'aprobada','lista_inicial_v2'),
 ('motorola','Motorola',ARRAY['motorola'],'aprobada','lista_inicial_v2'),
 ('samsung','Samsung',ARRAY['samsung'],'aprobada','lista_inicial_v2'),
 ('jbl','JBL',ARRAY['jbl'],'aprobada','lista_inicial_v2'),
 ('lusqtoff','Lusqtoff',ARRAY['lusqtoff'],'aprobada','lista_inicial_v2'),
 ('ledvance','Ledvance',ARRAY['ledvance','ledvace'],'aprobada','lista_inicial_v2'),
 ('futura','Futura',ARRAY['futura'],'aprobada','lista_inicial_v2'),
 ('gravity','Gravity',ARRAY['gravity'],'aprobada','lista_inicial_v2')
ON CONFLICT (codigo) DO NOTHING;

-- Marcas del extracto de catálogo guardado en Neon (public.productos), si existe en esta base.
DO $m$
BEGIN
  IF to_regclass('public.productos') IS NOT NULL THEN
    EXECUTE $q$
      INSERT INTO ecai.marcas (codigo, nombre, alias, estado, origen)
      SELECT DISTINCT ecai.slug(marca), initcap(marca), ARRAY[lower(marca)], 'aprobada', 'catalogo_neon'
      FROM public.productos WHERE marca IS NOT NULL AND marca !~* 'sin especificar' AND ecai.slug(marca) <> ''
      ON CONFLICT (codigo) DO NOTHING $q$;
  END IF;
END $m$;

-- Devuelve el código de la marca (aprobada o propuesta) o null si no se conoce.
CREATE OR REPLACE FUNCTION ecai.marca_normalizar(p text) RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT m.codigo FROM ecai.marcas m
  WHERE m.estado <> 'rechazada'
    AND (m.codigo = ecai.slug(p) OR ecai.slug(p) = ANY (SELECT ecai.slug(a) FROM unnest(m.alias) a))
  ORDER BY (m.estado = 'aprobada') DESC LIMIT 1;
$$;

-- Normaliza las marcas de una campaña. Las desconocidas quedan como propuesta para el resumen semanal.
CREATE OR REPLACE FUNCTION ecai.marcas_registrar(p_campana text, p_marcas jsonb) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE v text; c text; conocidas text[] := '{}'; nuevas text[] := '{}';
BEGIN
  FOR v IN SELECT btrim(x) FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(p_marcas) = 'array' THEN p_marcas ELSE '[]' END) x LOOP
    CONTINUE WHEN v = '' OR ecai.slug(v) IN ('', 'no_aplica', 'desconocido', 'null');
    c := ecai.marca_normalizar(v);
    IF c IS NULL THEN
      c := ecai.slug(v);
      INSERT INTO ecai.marcas (codigo, nombre, alias, estado, origen, campanas)
      VALUES (c, v, ARRAY[lower(v)], 'propuesta', 'ia_clasificacion', ARRAY[p_campana])
      ON CONFLICT (codigo) DO NOTHING;
      nuevas := nuevas || c;
    ELSIF (SELECT estado FROM ecai.marcas WHERE codigo = c) = 'propuesta' THEN
      nuevas := nuevas || c;
    END IF;
    UPDATE ecai.marcas SET campanas = array_append(campanas, p_campana) WHERE codigo = c AND NOT p_campana = ANY (campanas);
    IF NOT c = ANY (conocidas) THEN conocidas := conocidas || c; END IF;
  END LOOP;
  RETURN jsonb_build_object('marcas', to_jsonb(conocidas), 'propuestas', to_jsonb(nuevas));
END $$;

CREATE OR REPLACE VIEW ecai.v_marcas_propuestas AS
SELECT codigo, nombre, cardinality(campanas) AS campanas_n, campanas[1:5] AS campanas_ejemplo, propuesta_en
FROM ecai.marcas WHERE estado = 'propuesta' ORDER BY cardinality(campanas) DESC, nombre;

-- 5. Geografía flexible (ajuste 7): provincias, localidades y sucursales. Localidades y sucursales se agregan con aprobación.
CREATE TABLE IF NOT EXISTS ecai.geografia (
  tipo    text NOT NULL CHECK (tipo IN ('provincia','localidad','sucursal')),
  codigo  text NOT NULL,
  nombre  text NOT NULL,
  padre   text,
  estado  text NOT NULL DEFAULT 'aprobada' CHECK (estado IN ('aprobada','propuesta','rechazada')),
  PRIMARY KEY (tipo, codigo)
);
INSERT INTO ecai.geografia (tipo, codigo, nombre)
SELECT 'provincia', ecai.slug(n), n FROM unnest(ARRAY['Buenos Aires','Ciudad Autónoma de Buenos Aires','Catamarca','Chaco','Chubut','Córdoba',
  'Corrientes','Entre Ríos','Formosa','Jujuy','La Pampa','La Rioja','Mendoza','Misiones','Neuquén','Río Negro','Salta','San Juan',
  'San Luis','Santa Cruz','Santa Fe','Santiago del Estero','Tierra del Fuego','Tucumán']) n
ON CONFLICT DO NOTHING;
INSERT INTO ecai.geografia (tipo, codigo, nombre, padre) VALUES ('localidad', 'posadas', 'Posadas', 'misiones') ON CONFLICT DO NOTHING;

-- Normaliza la geografía que devuelve la IA: {alcance, provincias[], localidades[], sucursales[]}. Lo desconocido queda como propuesta.
CREATE OR REPLACE FUNCTION ecai.geografia_normalizar(p jsonb) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE t text; v text; c text; out jsonb := '{}'; lista text[]; nuevas text[] := '{}';
BEGIN
  FOREACH t IN ARRAY ARRAY['provincia','localidad','sucursal'] LOOP
    lista := '{}';
    FOR v IN SELECT btrim(x) FROM jsonb_array_elements_text(CASE WHEN jsonb_typeof(p->(t || 's')) = 'array' THEN p->(t || 's') WHEN t = 'localidad' AND jsonb_typeof(p->'localidades') = 'array' THEN p->'localidades' ELSE '[]' END) x LOOP
      c := ecai.slug(v);
      CONTINUE WHEN c = '';
      IF NOT EXISTS (SELECT 1 FROM ecai.geografia g WHERE g.tipo = t AND g.codigo = c) THEN
        IF t = 'provincia' THEN CONTINUE; END IF;     -- una provincia que no existe es un error del modelo: se descarta
        INSERT INTO ecai.geografia (tipo, codigo, nombre, estado) VALUES (t, c, v, 'propuesta') ON CONFLICT DO NOTHING;
        nuevas := nuevas || (t || ':' || c);
      END IF;
      IF NOT c = ANY (lista) THEN lista := lista || c; END IF;
    END LOOP;
    out := out || jsonb_build_object(CASE t WHEN 'localidad' THEN 'localidades' ELSE t || 's' END, to_jsonb(lista));
  END LOOP;
  RETURN out || jsonb_build_object('propuestas', to_jsonb(nuevas));
END $$;

-- 6. Público declarado v2 desde los segmentos y etiquetas de Mailchimp (incluye las etiquetas de los workflows de afinidad,
--    ajuste 5: solo lectura de lo ya guardado en Neon).
CREATE TABLE IF NOT EXISTS ecai.mapa_publico_declarado (
  patron    text PRIMARY KEY,           -- expresión regular sobre el nombre del segmento, etiqueta o grupo
  dimension text NOT NULL CHECK (dimension IN ('perfil','ciclo_vida','comportamiento')),
  codigo    text NOT NULL,
  nota      text
);
INSERT INTO ecai.mapa_publico_declarado (patron, dimension, codigo, nota) VALUES
 ('electricist', 'perfil', 'electricista', 'grupo y etiqueta Electricistas'),
 ('instalador', 'perfil', 'instalador', NULL),
 ('(contratist|constructor)', 'perfil', 'contratista_obra', NULL),
 ('empresa', 'perfil', 'empresa_institucion', 'grupo y etiqueta Empresas'),
 ('(ferreter|revend|mayorist)', 'perfil', 'comercio_revendedor', 'etiqueta Ferreteros'),
 ('(\mtest|prueba|interno|empleado)', 'perfil', 'interno_prueba', 'etiquetas TEST_ y EMPLEADO'),
 ('(\mnuevos\M|suscript|bienvenid|recien)', 'ciclo_vida', 'suscriptor_nuevo', NULL),
 ('(sin compras|\mleads?\M)', 'ciclo_vida', 'prospecto_sin_compra', 'Segmento: Sin compras (afinidad) y leads'),
 ('segmento: nuevo\M', 'ciclo_vida', 'primer_comprador', 'Segmento: Nuevo (afinidad)'),
 ('recurrente', 'ciclo_vida', 'cliente_recurrente', 'Segmento: Recurrente y Clientes recurrentes'),
 ('(en riesgo|reactivar)', 'ciclo_vida', 'cliente_en_riesgo', 'Segmento: En riesgo (afinidad, 180 días)'),
 ('(perdido|inactiv|dormid)', 'ciclo_vida', 'cliente_inactivo', 'Segmento: Perdido (afinidad, 365 días)'),
 ('^(etiqueta )?cliente( viumi)?$', 'ciclo_vida', 'cliente', 'etiqueta Cliente'),
 ('\mvip\M', 'comportamiento', 'alto_valor', 'Segmento: VIP y Clientes VIP'),
 ('carrito', 'comportamiento', 'carrito_abandonado', NULL),
 ('(afinidad|rubro:)', 'comportamiento', 'afinidad_categoria', 'etiquetas Afinidad: y Rubro:'),
 ('(hot ?sale|cyber|black friday)', 'comportamiento', 'sensible_promocion', 'etiquetas de fechas promocionales'),
 ('(no abrieron|no clicke|menos interesad|rebote)', 'comportamiento', 'interaccion_baja', NULL),
 ('(?<!no )(abrieron|clickearon)', 'comportamiento', 'interaccion_alta', NULL),
 ('capacitaci', 'comportamiento', 'interes_contenido_tecnico', 'grupo recordatorio capacitación')
ON CONFLICT (patron) DO NOTHING;

-- Lee la descripción de destinatarios (008) y devuelve perfil, ciclo de vida, comportamiento y provincias declarados.
-- Las partes excluidas ("(excluida)", "todos menos") no cuentan como público declarado.
CREATE OR REPLACE FUNCTION ecai.mc_declarado_v2(p_campana text) RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE d text; tipo_ text; parte text; partes text[]; perfil text[] := '{}'; ciclo text[] := '{}'; comp text[] := '{}';
        prov text[] := '{}'; r record; g record;
BEGIN
  SELECT sc.descripcion, sc.tipo INTO d, tipo_ FROM ecai.mc_segmentos_campana sc WHERE sc.campana_id = p_campana;
  IF d IS NULL THEN
    RETURN jsonb_build_object('perfil', '["desconocido"]'::jsonb, 'ciclo_vida', '["desconocido"]'::jsonb,
                              'comportamiento', '["desconocido"]'::jsonb, 'provincias', '[]'::jsonb, 'fuente', 'sin dato');
  END IF;
  IF tipo_ = 'toda_la_audiencia' THEN
    RETURN jsonb_build_object('perfil', '["audiencia_general"]'::jsonb, 'ciclo_vida', '["no_aplica"]'::jsonb,
                              'comportamiento', '["no_aplica"]'::jsonb, 'provincias', '[]'::jsonb, 'fuente', d);
  END IF;
  partes := regexp_split_to_array(regexp_replace(d, '^(Segmento|Todas|Cualquiera de): ', ''), ';\s*');
  FOREACH parte IN ARRAY partes LOOP
    CONTINUE WHEN parte ~* '(excluid|todos menos|excepto)';
    parte := lower(btrim(parte));
    FOR r IN SELECT * FROM ecai.mapa_publico_declarado LOOP
      IF parte ~* r.patron THEN
        IF r.dimension = 'perfil' AND NOT r.codigo = ANY (perfil) THEN perfil := perfil || r.codigo;
        ELSIF r.dimension = 'ciclo_vida' AND NOT r.codigo = ANY (ciclo) THEN ciclo := ciclo || r.codigo;
        ELSIF r.dimension = 'comportamiento' AND NOT r.codigo = ANY (comp) THEN comp := comp || r.codigo; END IF;
      END IF;
    END LOOP;
    FOR g IN SELECT codigo, nombre FROM ecai.geografia WHERE tipo = 'provincia' LOOP
      IF ecai.slug(parte) ~ ('(^|_)' || g.codigo || '(_|$)') AND NOT g.codigo = ANY (prov) THEN prov := prov || g.codigo; END IF;
    END LOOP;
  END LOOP;
  RETURN jsonb_build_object(
    'perfil', to_jsonb(CASE WHEN perfil = '{}' THEN ARRAY['audiencia_general'] ELSE perfil END),
    'ciclo_vida', to_jsonb(CASE WHEN ciclo = '{}' THEN ARRAY['no_aplica'] ELSE ciclo END),
    'comportamiento', to_jsonb(CASE WHEN comp = '{}' THEN ARRAY['no_aplica'] ELSE comp END),
    'provincias', to_jsonb(prov), 'fuente', d);
END $$;

-- 7. Mecanismos comerciales detectados por reglas (auditables), para comparar con lo que dice la IA.
CREATE OR REPLACE FUNCTION ecai.mc_mecanismos_reglas(p_texto text) RETURNS text[]
LANGUAGE sql IMMUTABLE AS $$
  SELECT COALESCE(array_agg(c ORDER BY o), '{}') FROM (VALUES
    (1, 'descuento_porcentaje', '\d{1,2}\s?%'),
    (2, 'descuento_monto', '(\$\s?\d[\d\.]*\s*(off|de descuento)|descuento de \$)'),
    (3, 'cuotas_sin_interes', 'cuotas?\s+sin\s+inter'),
    (4, 'envio_gratis', 'env[ií]os?\s+gratis'),
    (5, 'regalo_bonificacion', '(de regalo|te regalamos|bonificad)'),
    (6, 'combo_pack', '\m(combos?|packs?|kits?)\M'),
    (7, 'cupon_codigo', '(\mcup[oó]n|c[oó]digo de descuento|us[aá] el c[oó]digo)'),
    (8, 'oferta_tiempo_limitado', '(s[oó]lo\s+(por\s+)?hoy|[uú]ltim[oa]s\s+(d[ií]as|horas|unidades)|por tiempo limitado|hasta agotar)'),
    (9, 'plan_canje', 'plan\s+canje'),
    (10, 'financiacion_bancaria', '(\mbanco|bancari|mercado pago|billetera|tarjetas? naranja)'),
    (11, 'sorteo', '(sorteo|sorteamos|particip[aá]\s+y\s+gan|concurso)')
  ) AS m(o, c, re)
  WHERE COALESCE(p_texto, '') ~* m.re;
$$;

-- 8. Clasificación v2: tabla propia (la v1 sigue en ecai.mc_clasificacion).
CREATE TABLE IF NOT EXISTS ecai.mc_clasificacion_v2 (
  campana_id              text NOT NULL REFERENCES ecai.mc_campanas(id),
  prompt_version          integer NOT NULL,
  corrida                 smallint NOT NULL DEFAULT 1,
  categoria_principal     text,
  categorias_secundarias  text[] NOT NULL DEFAULT '{}',
  seccion_inferida        text,            -- a qué sección se parece (historial, ajuste 9)
  seccion_real            text,            -- sección asignada por el planificador o una persona (futuro)
  objetivo_principal      text,
  objetivo_secundario     text,
  tipo_contenido          text,
  formato                 text,
  nivel_tecnico           text,
  perfil_inferido         text[] NOT NULL DEFAULT '{}',
  perfil_declarado        text[] NOT NULL DEFAULT '{}',
  ciclo_inferido          text[] NOT NULL DEFAULT '{}',
  ciclo_declarado         text[] NOT NULL DEFAULT '{}',
  comportamiento_declarado text[] NOT NULL DEFAULT '{}',
  mecanismos              text[] NOT NULL DEFAULT '{}',
  mecanismos_reglas       text[] NOT NULL DEFAULT '{}',
  marcas                  text[] NOT NULL DEFAULT '{}',
  marcas_propuestas       text[] NOT NULL DEFAULT '{}',
  alcance                 text,
  geografia               jsonb NOT NULL DEFAULT '{}',
  provincias_declaradas   text[] NOT NULL DEFAULT '{}',
  canales                 text[] NOT NULL DEFAULT '{}',
  ocasion                 text,
  tematica                text,
  productos               text[] NOT NULL DEFAULT '{}',
  confianza               jsonb NOT NULL DEFAULT '{}',
  confianza_global        numeric(3,2),
  evidencia               jsonb NOT NULL DEFAULT '{}',
  evidencia_verificada    jsonb NOT NULL DEFAULT '{}',
  ambiguedad              text,
  justificacion           text,
  validacion              jsonb NOT NULL DEFAULT '[]',
  usa_contenido           boolean NOT NULL DEFAULT false,
  modelo                  text,
  prompt_hash             text,
  tokens_input            integer,
  tokens_output           integer,
  costo_usd               numeric(12,6),
  ejecucion_id            uuid REFERENCES ecai.ejecuciones(id),
  creado_en               timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (campana_id, prompt_version, corrida),
  CHECK (seccion_real IS NULL OR ecai.tax2_valida('seccion', seccion_real))
);

CREATE OR REPLACE FUNCTION ecai.mc_guardar_clasificacion_v4(p_ejecucion uuid, p_campana text, p_version integer, p_corrida integer,
  p_modelo text, p jsonb, p_meta jsonb DEFAULT '{}') RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE
  val jsonb := '[]'; l jsonb; x text; i int;
  dims constant text[] := ARRAY['categoria','seccion','objetivo','objetivo','tipo_contenido','formato','nivel_tecnico','alcance','ocasion'];
  claves constant text[] := ARRAY['categoria_principal','seccion_inferida','objetivo_principal','objetivo_secundario','tipo_contenido','formato','nivel_tecnico','alcance','ocasion'];
  v text[] := '{}';
  secs text[]; perfil text[]; ciclo text[]; mec text[]; canal text[];
  marcas jsonb; geo jsonb; decl jsonb; texto text; conf jsonb := CASE WHEN jsonb_typeof(p->'confianza') = 'object' THEN p->'confianza' ELSE '{}' END;
  ev jsonb := CASE WHEN jsonb_typeof(p->'evidencia') = 'object' THEN p->'evidencia' ELSE '{}' END;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ecai.mc_campanas WHERE id = p_campana) THEN RAISE EXCEPTION 'Campaña inexistente: %', p_campana; END IF;
  FOR i IN 1..array_length(dims, 1) LOOP
    x := ecai.tax2_normalizar(dims[i], p->>claves[i]);
    IF claves[i] = 'objetivo_secundario' AND (p->>claves[i] IS NULL OR p->>claves[i] = '') THEN x := 'no_aplica'; END IF;
    IF x IS NULL THEN val := val || jsonb_build_object('campo', claves[i], 'valor', p->>claves[i]); x := 'desconocido'; END IF;
    v := v || x;
  END LOOP;
  IF v[4] = v[3] THEN v[4] := 'no_aplica'; END IF;
  l := ecai.tax2_normalizar_lista('categoria', p->'categorias_secundarias', v[1]);
  secs := ARRAY(SELECT jsonb_array_elements_text(l->'ok')); val := val || (SELECT COALESCE(jsonb_agg(jsonb_build_object('campo','categorias_secundarias','valor',e)), '[]') FROM jsonb_array_elements_text(l->'invalidos') e);
  secs := array_remove(array_remove(secs, 'desconocido'), 'no_aplica');
  l := ecai.tax2_normalizar_lista('perfil', p->'perfil_inferido');
  perfil := ARRAY(SELECT jsonb_array_elements_text(l->'ok')); val := val || (SELECT COALESCE(jsonb_agg(jsonb_build_object('campo','perfil_inferido','valor',e)), '[]') FROM jsonb_array_elements_text(l->'invalidos') e);
  l := ecai.tax2_normalizar_lista('ciclo_vida', p->'ciclo_inferido');
  ciclo := ARRAY(SELECT jsonb_array_elements_text(l->'ok')); val := val || (SELECT COALESCE(jsonb_agg(jsonb_build_object('campo','ciclo_inferido','valor',e)), '[]') FROM jsonb_array_elements_text(l->'invalidos') e);
  l := ecai.tax2_normalizar_lista('mecanismo', p->'mecanismos');
  mec := ARRAY(SELECT jsonb_array_elements_text(l->'ok')); val := val || (SELECT COALESCE(jsonb_agg(jsonb_build_object('campo','mecanismos','valor',e)), '[]') FROM jsonb_array_elements_text(l->'invalidos') e);
  l := ecai.tax2_normalizar_lista('canal', p->'canales');
  canal := ARRAY(SELECT jsonb_array_elements_text(l->'ok')); val := val || (SELECT COALESCE(jsonb_agg(jsonb_build_object('campo','canales','valor',e)), '[]') FROM jsonb_array_elements_text(l->'invalidos') e);
  IF perfil = '{}' THEN perfil := ARRAY['desconocido']; END IF;
  IF ciclo = '{}' THEN ciclo := ARRAY['desconocido']; END IF;
  IF mec = '{}' THEN mec := ARRAY['desconocido']; END IF;
  IF canal = '{}' THEN canal := ARRAY['desconocido']; END IF;
  marcas := ecai.marcas_registrar(p_campana, p->'marcas');
  geo := ecai.geografia_normalizar(CASE WHEN jsonb_typeof(p->'geografia') = 'object' THEN p->'geografia' ELSE '{}' END);
  decl := ecai.mc_declarado_v2(p_campana);
  SELECT concat_ws(' ', c.asunto, c.datos->'settings'->>'preview_text', c.titulo, x2.texto) INTO texto
  FROM ecai.mc_campanas c LEFT JOIN ecai.mc_contenidos x2 ON x2.campana_id = c.id WHERE c.id = p_campana;

  INSERT INTO ecai.mc_clasificacion_v2 (campana_id, prompt_version, corrida, categoria_principal, categorias_secundarias, seccion_inferida,
      objetivo_principal, objetivo_secundario, tipo_contenido, formato, nivel_tecnico, perfil_inferido, perfil_declarado, ciclo_inferido,
      ciclo_declarado, comportamiento_declarado, mecanismos, mecanismos_reglas, marcas, marcas_propuestas, alcance, geografia,
      provincias_declaradas, canales, ocasion, tematica, productos, confianza, confianza_global, evidencia, evidencia_verificada,
      ambiguedad, justificacion, validacion, usa_contenido, modelo, prompt_hash, tokens_input, tokens_output, costo_usd, ejecucion_id)
  VALUES (p_campana, p_version, p_corrida, v[1], secs, v[2], v[3], v[4], v[5], v[6], v[7], perfil,
      ARRAY(SELECT jsonb_array_elements_text(decl->'perfil')), ciclo, ARRAY(SELECT jsonb_array_elements_text(decl->'ciclo_vida')),
      ARRAY(SELECT jsonb_array_elements_text(decl->'comportamiento')), mec, ecai.mc_mecanismos_reglas(texto),
      ARRAY(SELECT jsonb_array_elements_text(marcas->'marcas')), ARRAY(SELECT jsonb_array_elements_text(marcas->'propuestas')),
      v[8], geo, ARRAY(SELECT jsonb_array_elements_text(decl->'provincias')), canal, v[9], p->>'tematica',
      COALESCE(ARRAY(SELECT jsonb_array_elements_text(CASE WHEN jsonb_typeof(p->'productos') = 'array' THEN p->'productos' ELSE '[]' END)), '{}'),
      conf, LEAST(GREATEST((CASE WHEN jsonb_typeof(conf->'global') = 'number' THEN (conf->>'global')::numeric END), 0), 1),
      ev, ecai.mc_verificar_evidencia(p_campana, ev), NULLIF(p->>'ambiguedad', ''), p->>'justificacion', val,
      COALESCE((p_meta->>'usa_contenido')::boolean, false), p_modelo, p_meta->>'prompt_hash',
      (p_meta->>'tokens_input')::int, (p_meta->>'tokens_output')::int, (p_meta->>'costo_usd')::numeric, p_ejecucion)
  ON CONFLICT (campana_id, prompt_version, corrida) DO UPDATE SET
    categoria_principal = EXCLUDED.categoria_principal, categorias_secundarias = EXCLUDED.categorias_secundarias,
    seccion_inferida = EXCLUDED.seccion_inferida, objetivo_principal = EXCLUDED.objetivo_principal, objetivo_secundario = EXCLUDED.objetivo_secundario,
    tipo_contenido = EXCLUDED.tipo_contenido, formato = EXCLUDED.formato, nivel_tecnico = EXCLUDED.nivel_tecnico,
    perfil_inferido = EXCLUDED.perfil_inferido, perfil_declarado = EXCLUDED.perfil_declarado, ciclo_inferido = EXCLUDED.ciclo_inferido,
    ciclo_declarado = EXCLUDED.ciclo_declarado, comportamiento_declarado = EXCLUDED.comportamiento_declarado,
    mecanismos = EXCLUDED.mecanismos, mecanismos_reglas = EXCLUDED.mecanismos_reglas, marcas = EXCLUDED.marcas,
    marcas_propuestas = EXCLUDED.marcas_propuestas, alcance = EXCLUDED.alcance, geografia = EXCLUDED.geografia,
    provincias_declaradas = EXCLUDED.provincias_declaradas, canales = EXCLUDED.canales, ocasion = EXCLUDED.ocasion,
    tematica = EXCLUDED.tematica, productos = EXCLUDED.productos, confianza = EXCLUDED.confianza, confianza_global = EXCLUDED.confianza_global,
    evidencia = EXCLUDED.evidencia, evidencia_verificada = EXCLUDED.evidencia_verificada, ambiguedad = EXCLUDED.ambiguedad,
    justificacion = EXCLUDED.justificacion, validacion = EXCLUDED.validacion, usa_contenido = EXCLUDED.usa_contenido,
    modelo = EXCLUDED.modelo, prompt_hash = EXCLUDED.prompt_hash, tokens_input = EXCLUDED.tokens_input,
    tokens_output = EXCLUDED.tokens_output, costo_usd = EXCLUDED.costo_usd, ejecucion_id = EXCLUDED.ejecucion_id, creado_en = now();
  RETURN jsonb_build_object('campana', p_campana, 'version', p_version, 'corrida', p_corrida, 'validacion', val,
    'marcas_propuestas', marcas->'propuestas', 'geografia_propuesta', geo->'propuestas',
    'evidencia_verificada', ecai.mc_verificar_evidencia(p_campana, ev));
END $$;

-- Lote para clasificar con la v2 (mismo contenido que 008, sin métricas).
CREATE OR REPLACE FUNCTION ecai.mc_muestra_para_clasificar_v2(p_muestra text, p_version integer, p_corrida integer, p_max_caracteres integer DEFAULT 6000)
RETURNS jsonb LANGUAGE sql STABLE AS $$
  SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id', c.id, 'asunto', c.asunto, 'preheader', c.datos->'settings'->>'preview_text', 'titulo_interno', c.titulo,
      'fecha', to_char(c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires', 'YYYY-MM-DD'),
      'publico_declarado', COALESCE(sc.descripcion, 'sin dato'),
      'contenido', COALESCE(left(x.texto, p_max_caracteres), 'sin contenido')) ORDER BY c.enviada_en), '[]')
  FROM ecai.mc_muestras m
  JOIN ecai.mc_campanas c ON c.id = m.campana_id
  LEFT JOIN ecai.mc_segmentos_campana sc ON sc.campana_id = c.id
  LEFT JOIN ecai.mc_contenidos x ON x.campana_id = c.id
  WHERE m.muestra = p_muestra AND (p_corrida = 1 OR m.repetir)
    AND NOT EXISTS (SELECT 1 FROM ecai.mc_clasificacion_v2 k WHERE k.campana_id = c.id AND k.prompt_version = p_version AND k.corrida = p_corrida);
$$;

-- 9. Revisión humana o de Claude por campo: la precisión real se mide acá, separada de la confianza que declara el modelo.
CREATE TABLE IF NOT EXISTS ecai.mc_revision (
  campana_id     text NOT NULL REFERENCES ecai.mc_campanas(id),
  prompt_version integer NOT NULL,
  corrida        smallint NOT NULL DEFAULT 1,
  campo          text NOT NULL,
  revisor        text NOT NULL CHECK (revisor IN ('claude','gustavo')),
  veredicto      text NOT NULL CHECK (veredicto IN ('correcto','parcial','incorrecto','ambiguo')),
  valor_esperado text,
  nota           text,
  creado_en      timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (campana_id, prompt_version, corrida, campo, revisor)
);

-- Recibe [{campana, version, corrida, campo, revisor, veredicto, valor_esperado, nota}].
CREATE OR REPLACE FUNCTION ecai.mc_revision_guardar(p jsonb) RETURNS integer
LANGUAGE sql AS $$
  WITH ins AS (
    INSERT INTO ecai.mc_revision (campana_id, prompt_version, corrida, campo, revisor, veredicto, valor_esperado, nota)
    SELECT r->>'campana', (r->>'version')::int, COALESCE((r->>'corrida')::int, 1), r->>'campo', r->>'revisor', r->>'veredicto',
           r->>'valor_esperado', r->>'nota'
    FROM jsonb_array_elements(p) r
    ON CONFLICT (campana_id, prompt_version, corrida, campo, revisor) DO UPDATE SET veredicto = EXCLUDED.veredicto,
      valor_esperado = EXCLUDED.valor_esperado, nota = EXCLUDED.nota, creado_en = now()
    RETURNING 1)
  SELECT count(*)::int FROM ins;
$$;

-- Precisión por campo: parcial cuenta medio acierto; los ambiguos se informan aparte y no entran al denominador.
CREATE OR REPLACE VIEW ecai.v_precision_v2 AS
SELECT prompt_version, revisor, campo, count(*) AS revisados,
       count(*) FILTER (WHERE veredicto = 'correcto') AS correctos, count(*) FILTER (WHERE veredicto = 'parcial') AS parciales,
       count(*) FILTER (WHERE veredicto = 'incorrecto') AS incorrectos, count(*) FILTER (WHERE veredicto = 'ambiguo') AS ambiguos,
       round((count(*) FILTER (WHERE veredicto = 'correcto') + 0.5 * count(*) FILTER (WHERE veredicto = 'parcial'))::numeric
             / NULLIF(count(*) FILTER (WHERE veredicto <> 'ambiguo'), 0), 2) AS precision
FROM ecai.mc_revision GROUP BY 1, 2, 3;

-- Calibración: ¿la confianza declarada por el modelo predice la precisión real?
CREATE OR REPLACE VIEW ecai.v_confianza_vs_precision AS
SELECT r.prompt_version, r.revisor,
       CASE WHEN (k.confianza->>(CASE r.campo WHEN 'categoria_principal' THEN 'categoria' WHEN 'seccion_inferida' THEN 'seccion'
                  WHEN 'objetivo_principal' THEN 'objetivo' WHEN 'perfil_inferido' THEN 'perfil' ELSE r.campo END))::numeric >= 0.9 THEN 'alta (>= 0,9)'
            WHEN (k.confianza->>(CASE r.campo WHEN 'categoria_principal' THEN 'categoria' WHEN 'seccion_inferida' THEN 'seccion'
                  WHEN 'objetivo_principal' THEN 'objetivo' WHEN 'perfil_inferido' THEN 'perfil' ELSE r.campo END))::numeric >= 0.7 THEN 'media (0,7 a 0,9)'
            WHEN k.confianza ? (CASE r.campo WHEN 'categoria_principal' THEN 'categoria' WHEN 'seccion_inferida' THEN 'seccion'
                  WHEN 'objetivo_principal' THEN 'objetivo' WHEN 'perfil_inferido' THEN 'perfil' ELSE r.campo END) THEN 'baja (< 0,7)'
            ELSE 'sin dato' END AS confianza_declarada,
       count(*) AS revisados,
       round((count(*) FILTER (WHERE r.veredicto = 'correcto') + 0.5 * count(*) FILTER (WHERE r.veredicto = 'parcial'))::numeric
             / NULLIF(count(*) FILTER (WHERE r.veredicto <> 'ambiguo'), 0), 2) AS precision_real
FROM ecai.mc_revision r
JOIN ecai.mc_clasificacion_v2 k ON k.campana_id = r.campana_id AND k.prompt_version = r.prompt_version AND k.corrida = r.corrida
WHERE jsonb_typeof(k.confianza) = 'object'
GROUP BY 1, 2, 3;

-- 10. Vistas de revisión y consistencia de la v2.
CREATE OR REPLACE VIEW ecai.v_clasificacion_v2_revision AS
SELECT m.muestra, k.prompt_version, k.corrida, c.id AS campana_id,
       to_char(c.enviada_en AT TIME ZONE 'America/Argentina/Buenos_Aires', 'YYYY-MM-DD') AS fecha, c.asunto, c.titulo,
       sc.descripcion AS destinatarios, k.categoria_principal, k.categorias_secundarias, k.seccion_inferida, k.objetivo_principal,
       k.objetivo_secundario, k.tipo_contenido, k.formato, k.nivel_tecnico, k.perfil_inferido, k.perfil_declarado, k.ciclo_inferido,
       k.ciclo_declarado, k.comportamiento_declarado, k.mecanismos, k.mecanismos_reglas, k.marcas, k.marcas_propuestas, k.alcance,
       k.geografia, k.provincias_declaradas, k.canales, k.ocasion, k.tematica, k.productos, k.confianza, k.confianza_global,
       k.evidencia, k.evidencia_verificada, k.ambiguedad, k.justificacion, k.validacion, k.usa_contenido, k.modelo, k.prompt_hash,
       k.tokens_input, k.tokens_output, k.costo_usd
FROM ecai.mc_muestras m
JOIN ecai.mc_campanas c ON c.id = m.campana_id
JOIN ecai.mc_clasificacion_v2 k ON k.campana_id = m.campana_id
LEFT JOIN ecai.mc_segmentos_campana sc ON sc.campana_id = m.campana_id;

CREATE OR REPLACE VIEW ecai.v_clasificacion_v2_consistencia AS
SELECT a.campana_id, a.prompt_version,
       a.categoria_principal = b.categoria_principal AS igual_categoria,
       a.categorias_secundarias @> b.categorias_secundarias AND b.categorias_secundarias @> a.categorias_secundarias AS igual_secundarias,
       a.seccion_inferida = b.seccion_inferida AS igual_seccion,
       a.objetivo_principal = b.objetivo_principal AS igual_objetivo,
       a.tipo_contenido = b.tipo_contenido AS igual_tipo,
       a.formato = b.formato AS igual_formato,
       a.nivel_tecnico = b.nivel_tecnico AS igual_nivel,
       a.perfil_inferido @> b.perfil_inferido AND b.perfil_inferido @> a.perfil_inferido AS igual_perfil,
       a.mecanismos @> b.mecanismos AND b.mecanismos @> a.mecanismos AS igual_mecanismos,
       a.marcas @> b.marcas AND b.marcas @> a.marcas AS igual_marcas,
       a.alcance = b.alcance AS igual_alcance,
       a.canales @> b.canales AND b.canales @> a.canales AS igual_canales,
       a.ocasion = b.ocasion AS igual_ocasion,
       abs(a.confianza_global - b.confianza_global) AS dif_confianza
FROM ecai.mc_clasificacion_v2 a
JOIN ecai.mc_clasificacion_v2 b ON b.campana_id = a.campana_id AND b.prompt_version = a.prompt_version AND b.corrida = 2
WHERE a.corrida = 1;

-- Clasificaciones v1 traducidas a v2 con su equivalencia: muestra qué casos requieren reclasificación (ajuste 13).
CREATE OR REPLACE VIEW ecai.v_clasificacion_v1_en_v2 AS
SELECT k.campana_id, k.prompt_version, k.corrida, d.campo, d.valor_v1, e.dimension_v2, e.codigo_v2, COALESCE(e.tipo, 'sin_equivalencia') AS tipo
FROM ecai.mc_clasificacion k
CROSS JOIN LATERAL (VALUES ('categoria', COALESCE(k.categoria_principal, k.categorias[1])), ('ocasion', k.ocasion),
                           ('tipo_contenido', k.tipo_contenido), ('objetivo', k.objetivo), ('formato', k.formato),
                           ('publico', COALESCE(k.publico_inferido, k.publico))) AS d(campo, valor_v1)
LEFT JOIN ecai.taxonomia_equivalencias e ON e.dimension_v1 = d.campo AND e.codigo_v1 = d.valor_v1
WHERE d.valor_v1 IS NOT NULL;

-- 11. Validación de categorías con el catálogo disponible en Neon (ajuste 2). Hoy public.productos solo trae protecciones:
--     las demás subcategorías quedan "sin datos en Neon" hasta tener una exportación del catálogo.
CREATE TABLE IF NOT EXISTS ecai.catalogo_mapa (
  patron_linea text PRIMARY KEY,
  categoria    text NOT NULL CHECK (ecai.tax2_valida('categoria', categoria))
);
INSERT INTO ecai.catalogo_mapa (patron_linea, categoria) VALUES
 ('(termica|diferencial|disyuntor|proteccion)', 'electricidad.proteccion'),
 ('(cable|conductor)', 'electricidad.conductores'),
 ('(cano|cana|caja|bandeja)', 'electricidad.canalizacion'),
 ('(tablero|gabinete)', 'electricidad.tableros'),
 ('(toma|llave|modulo)', 'electricidad.tomas_llaves'),
 ('(contactor|rele|guardamotor)', 'electricidad.automatizacion'),
 ('(domotic|smart|wifi|zigbee)', 'electricidad.domotica'),
 ('(media tension|seccionador)', 'electricidad.media_tension'),
 ('(industrial|high bay|campana)', 'iluminacion.industrial'),
 ('(alumbrado|vial)', 'iluminacion.publica')
ON CONFLICT DO NOTHING;

CREATE OR REPLACE FUNCTION ecai.taxonomia_validar_catalogo() RETURNS jsonb
LANGUAGE plpgsql STABLE AS $$
DECLARE r jsonb; total int;
BEGIN
  IF to_regclass('public.productos') IS NULL THEN
    RETURN jsonb_build_object('fuente', 'public.productos', 'disponible', false);
  END IF;
  EXECUTE $q$
    WITH p AS (SELECT translate(lower(concat_ws(' ', rubro, linea, nombre_producto)), 'áéíóúñ', 'aeioun') AS t FROM public.productos),
    asignado AS (SELECT p.t, (SELECT m.categoria FROM ecai.catalogo_mapa m WHERE p.t ~ m.patron_linea ORDER BY m.patron_linea LIMIT 1) AS cat FROM p)
    SELECT jsonb_build_object('productos', count(*), 'por_categoria',
             (SELECT COALESCE(jsonb_object_agg(cat, n), '{}') FROM (SELECT COALESCE(cat, 'sin_mapa') cat, count(*) n FROM asignado GROUP BY 1) z),
             'subcategorias_sin_datos',
             (SELECT COALESCE(jsonb_agg(t.codigo ORDER BY t.orden), '[]') FROM ecai.taxonomia_v2 t
               WHERE t.dimension = 'categoria' AND t.nivel = 2 AND t.codigo NOT IN (SELECT cat FROM asignado WHERE cat IS NOT NULL)))
    FROM asignado $q$ INTO r;
  RETURN r || jsonb_build_object('fuente', 'public.productos', 'disponible', true);
END $$;

-- 12. Prompt v4 de clasificación con la taxonomía v2 completa y evidencia por campo.
UPDATE ecai.modelos SET max_tokens_salida = 4000 WHERE rol = 'clasificador' AND max_tokens_salida < 4000;

DO $p$
DECLARE tax text; cats text; sistema text;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v4 taxonomía v2%') THEN RETURN; END IF;
  SELECT string_agg(p.codigo || ': ' || (SELECT string_agg(h.codigo || COALESCE(' (' || h.descripcion || ')', ''), ', ' ORDER BY h.orden)
                                          FROM ecai.taxonomia_v2 h WHERE h.dimension = 'categoria' AND h.padre = p.codigo), E'\n' ORDER BY p.orden)
    INTO cats FROM ecai.taxonomia_v2 p WHERE p.dimension = 'categoria' AND p.nivel = 1;
  SELECT string_agg('- ' || dimension || ': ' || codigos, E'\n' ORDER BY ord) INTO tax FROM (
    SELECT dimension, string_agg(codigo || COALESCE(' (' || descripcion || ')', ''), ', ' ORDER BY orden) AS codigos,
           array_position(ARRAY['seccion','objetivo','tipo_contenido','formato','nivel_tecnico','perfil','ciclo_vida','mecanismo','alcance','canal','ocasion'], dimension) AS ord
    FROM ecai.taxonomia_v2 WHERE estado <> 'retirado' AND nivel <> 0
      AND dimension IN ('seccion','objetivo','tipo_contenido','formato','nivel_tecnico','perfil','ciclo_vida','mecanismo','alcance','canal','ocasion')
    GROUP BY dimension) t;
  sistema := 'Sos analista editorial de Electro Misiones, tienda de Misiones, Argentina, que quiere ser referente nacional en electricidad. '
    || 'Describís una campaña de email ya enviada. Tu tarea es describir, no evaluar: no sabés cómo le fue a la campaña ni importa.' || E'\n'
    || 'Datos: asunto, preheader, título interno, fecha, destinatarios elegidos por quien la envió (publico_declarado) y texto completo del correo (contenido).' || E'\n\n'
    || 'Categorías (usá SIEMPRE el código de nivel 2, por ejemplo electricidad.proteccion; si solo sabés el nivel 1, usá su .general):' || E'\n' || cats || E'\n\n'
    || 'Otras dimensiones (usá solo estos códigos):' || E'\n' || tax || E'\n\n'
    || 'En todas las dimensiones podés usar desconocido (corresponde pero el texto no alcanza para decidir) o no_aplica (la dimensión no corresponde a esta campaña, por ejemplo mecanismos en un correo institucional). No son lo mismo.' || E'\n\n'
    || 'Reglas:' || E'\n'
    || '- categoria_principal: la de más peso en el contenido. categorias_secundarias: otras con productos concretos (0 a 4). Si ninguna domina, transversal.multicategoria.' || E'\n'
    || '- seccion_inferida: a cuál de las 9 secciones editoriales se PARECE el correo, aunque en su momento no existían. Una oferta pura es beneficios_electro. Correos de carrito o permiso: no_aplica.' || E'\n'
    || '- objetivo_principal y objetivo_secundario (no_aplica si no hay un segundo objetivo claro).' || E'\n'
    || '- tipo_contenido, formato y seccion_inferida son cosas distintas: qué es el mensaje, cómo está armado y a qué sección se parece.' || E'\n'
    || '- formato prueba_producto, caso_practico, entrevista o historia SOLO si el correo muestra una prueba, un caso o una persona reales.' || E'\n'
    || '- nivel_tecnico: según el lenguaje y los datos técnicos del texto, no según el producto.' || E'\n'
    || '- perfil_inferido (lista): a quién le habla el texto. Separá electricista, instalador y contratista_obra solo si el texto lo permite; si habla a profesionales en general, profesional_sin_distinguir. Si no apunta a nadie en particular, audiencia_general. No copies el público declarado.' || E'\n'
    || '- ciclo_inferido (lista): solo si el texto apunta a un momento del cliente (bienvenida, carrito, reactivación); si no, no_aplica.' || E'\n'
    || '- No clasifiques comportamiento comercial: sale de los segmentos, no del texto.' || E'\n'
    || '- mecanismos (lista): todos los mecanismos comerciales que el correo ofrece; no_aplica si no hay ninguno.' || E'\n'
    || '- marcas (lista): marcas comerciales tal como aparecen en el texto, sin inventar. Lista vacía si no hay.' || E'\n'
    || '- alcance y geografia: objeto con provincias, localidades y sucursales mencionadas (listas, pueden ir vacías). Si no hay mención geográfica y es venta online, online_sin_restriccion.' || E'\n'
    || '- canales (lista): canales de venta o contacto que el correo ofrece (tienda_online, sucursal_fisica, whatsapp, telefono, vendedor_b2b).' || E'\n'
    || '- ocasion: la fecha comercial que el correo aprovecha; si no hay, no_aplica.' || E'\n'
    || '- productos: hasta 6 productos mencionados, tal como aparecen.' || E'\n'
    || '- evidencia: objeto con una cita por campo (categoria, seccion, objetivo, tipo_contenido, formato, nivel_tecnico, perfil, mecanismos, alcance, canales, ocasion), copiada EXACTAMENTE del asunto, preheader, título o contenido, de 3 a 15 palabras, sin cambiar ni una letra. Si ningún texto respalda el campo, null.' || E'\n'
    || '- confianza: objeto de 0 a 1 por campo (categoria, seccion, objetivo, tipo_contenido, formato, nivel_tecnico, perfil, mecanismos, alcance, canales, ocasion) y global. Bajala si dudás o falta contenido.' || E'\n'
    || '- ambiguedad: una frase si dudaste entre dos códigos (cuáles y por qué); si no, null.' || E'\n'
    || '- No inventes datos. Si el contenido dice "sin contenido", basate en el resto y bajá la confianza.' || E'\n\n'
    || 'Respondé solo con un objeto JSON con estas claves: categoria_principal, categorias_secundarias, seccion_inferida, objetivo_principal, objetivo_secundario, '
    || 'tipo_contenido, formato, nivel_tecnico, perfil_inferido, ciclo_inferido, mecanismos, marcas, alcance, geografia, canales, ocasion, tematica (2 a 5 palabras), '
    || 'productos, evidencia, confianza, ambiguedad, justificacion (una frase).';
  PERFORM ecai.prompt_publicar('clasificacion.campana', 'clasificador', sistema,
    'Campaña:' || E'\n' || repeat(chr(123), 2) || 'campana' || repeat(chr(125), 2),
    '["campana"]', 'v4 taxonomía v2 010: 13 dimensiones, secciones inferidas, nivel técnico, perfiles separados, mecanismos, marcas, geografía y canal, con evidencia');
END $p$;

GRANT SELECT ON ecai.taxonomia_v2, ecai.taxonomia_equivalencias, ecai.marcas, ecai.geografia, ecai.mapa_publico_declarado,
  ecai.mc_clasificacion_v2, ecai.mc_revision, ecai.catalogo_mapa, ecai.v_marcas_propuestas, ecai.v_precision_v2, ecai.v_confianza_vs_precision,
  ecai.v_clasificacion_v2_revision, ecai.v_clasificacion_v2_consistencia, ecai.v_clasificacion_v1_en_v2 TO ecai_ro, ecai_rw;
GRANT INSERT, UPDATE ON ecai.marcas, ecai.geografia, ecai.mc_clasificacion_v2, ecai.mc_revision TO ecai_rw;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;

INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('010', 'Etapa 2: taxonomía v2 con 13 ajustes, equivalencias v1, marcas, geografía, revisión y prompt v4')
ON CONFLICT (version) DO NOTHING;
COMMIT;
