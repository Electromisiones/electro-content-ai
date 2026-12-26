-- Electro Content AI · Migración 014 · Prompt v7: correcciones de la prueba de regresión del prompt v6 (2026-12-26)
-- La regresión sobre las 30 campañas de prueba mostró cuatro desvíos respecto de la v5 y de las referencias de Gustavo:
--  1. con dos familias empatadas el modelo usaba multicategoría, incluso con electricidad e iluminación (referencia de Gustavo:
--     principal y secundaria). Multicategoría queda para tres o más familias, o para correos que se presentan como de varias
--     familias en general (decisión 5 de Gustavo, sin exigir tres familias en ese caso);
--  2. formato desconocido en correos que sí listan productos o nombran un producto en el preheader;
--  3. perfil inestable entre ejecuciones: se explicitan qué señales cuentan como evidencia de cada perfil (decisión 2);
--  4. canal: los botones «Ver producto» del cuerpo llevan a la tienda online y cuentan como evidencia de venta online.
-- Taxonomía sin cambios (2.2). Solo datos guardados en Neon. Nada de PrestaShop. Sin llaves dobles literales (ADR-004).
BEGIN;

CREATE OR REPLACE FUNCTION ecai.mc_canal_online_explicito(p_texto text) RETURNS boolean
LANGUAGE sql IMMUTABLE AS $$
  SELECT regexp_replace(COALESCE(p_texto, ''), 'visita nuestra tienda', '', 'gi')
         ~* '(carrito|tienda online|tienda virtual|compr[aá]\w*\s+(online|en l[ií]nea|en la web|desde (tu casa|la web|el celular))|en nuestra web|nuestro sitio|electromisiones\.com|ver producto)';
$$;

DO $p$
DECLARE s text;
BEGIN
  IF EXISTS (SELECT 1 FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v7 regresión%') THEN RETURN; END IF;
  SELECT sistema INTO s FROM ecai.prompts WHERE clave = 'clasificacion.campana' AND notas LIKE 'v6 taxonomía 2.2%';
  IF s IS NULL THEN RAISE EXCEPTION 'No se encontró el prompt v6'; END IF;
  s := replace(s,
    '- transversal.multicategoria cuando hay productos de dos o más familias de nivel 1 y ninguna domina, o cuando el correo se presenta como de varias familias en general (por ejemplo "tecnología y electrodomésticos"); registrá igual las familias en categorias_secundarias. Si una familia domina, usala como principal y las demás como secundarias.',
    '- transversal.multicategoria cuando hay productos de tres o más familias de nivel 1 sin que una domine, o cuando el asunto o el preheader presentan el correo como de varias familias en general (por ejemplo "tecnología y electrodomésticos"), aunque sean dos; registrá igual las familias en categorias_secundarias. Con dos familias y productos concretos, la de más productos es la principal y la otra la secundaria; si empatan, desempata el asunto, y si el asunto no ayuda, el primer producto. Electricidad con iluminación, y aire acondicionado con ventilación, van SIEMPRE como principal y secundaria, nunca como multicategoría.');
  s := replace(s,
    '- formato: si el correo es casi todo imágenes y el texto no alcanza para saber cómo está armado, desconocido (no lo adivines).',
    '- formato: si el cuerpo lista varios productos, catalogo_ofertas aunque no muestre precios; si el asunto, el preheader, los asuntos A/B o el cuerpo presentan uno o dos productos concretos, producto_destacado. desconocido solo si el correo es casi todo imágenes y ningún texto permite saber cómo está armado (no lo adivines).');
  s := replace(s,
    'Podés poner más de un perfil cuando el texto da evidencia de cada uno.',
    'Podés poner más de un perfil cuando el texto da evidencia de cada uno. Cuenta como evidencia de consumidor_hogar que hable de la casa, la familia, regalos o fechas familiares (tu hogar, para mamá, los chicos, regalá); de consumidor_proyecto, reformas, arreglos o hacelo vos; de un perfil profesional, que se dirija a electricistas, instaladores u obras o hable del oficio. Una lista de productos sin ninguna de esas señales no alcanza: desconocido.');
  s := replace(s,
    'Si el asunto, el preheader o el cuerpo mencionan el carrito, la tienda online, la web o comprar online, tienda_online.',
    'Si el asunto, el preheader o el cuerpo mencionan el carrito, la tienda online, la web o comprar online, o el cuerpo tiene botones Ver producto, tienda_online.');
  IF s NOT LIKE '%nunca como multicategoría%' OR s NOT LIKE '%catalogo_ofertas aunque no muestre precios%'
     OR s NOT LIKE '%Cuenta como evidencia de consumidor_hogar%' OR s NOT LIKE '%botones Ver producto%' THEN
    RAISE EXCEPTION 'El prompt v7 no quedó completo';
  END IF;
  PERFORM ecai.prompt_publicar('clasificacion.campana', 'clasificador', s,
    'Campaña:' || chr(10) || repeat(chr(123), 2) || 'campana' || repeat(chr(125), 2),
    '["campana"]', 'v7 regresión 014: multicategoría con dos familias solo si el correo se presenta así; formato por productos listados; evidencia de perfil; Ver producto es venta online');
END $p$;

GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA ecai TO ecai_rw;
INSERT INTO ecai.schema_migrations (version, descripcion) VALUES ('014', 'Etapa 2: prompt v7 con las correcciones de la regresión del v6')
ON CONFLICT (version) DO NOTHING;
COMMIT;
