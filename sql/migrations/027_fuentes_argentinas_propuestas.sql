-- 027 · Fuentes técnicas argentinas PROPUESTAS para aprobación de Gustavo (2026-12-30). Ninguna queda aprobada desde acá:
-- el incorporador de fuentes solo descarga dominios con estado «aprobado».
INSERT INTO ecai.fuente_dominios (dominio, editor, tipo, estado, licencia_nota, motivo, propuesto_por) VALUES
 ('argentina.gob.ar', 'Gobierno nacional (ENRE, SRT, Secretaría de Comercio)', 'organismo', 'propuesto',
  'Contenido público oficial; citar la fuente. Usar solo páginas del ENRE, la SRT y Seguridad Eléctrica de Comercio.',
  'Consejos oficiales de seguridad eléctrica para usuarios (ENRE), Manual de prevención para la actividad eléctrica (SRT) y régimen de certificación de productos eléctricos (Res. 169/2018).', 'claude'),
 ('boletinoficial.gob.ar', 'Boletín Oficial de la República Argentina', 'normativa', 'propuesto',
  'Normas oficiales de acceso público; citar número y fecha. No reemplaza a las reglamentaciones AEA pagas.',
  'Texto oficial de resoluciones sobre seguridad eléctrica de productos y certificación.', 'claude'),
 ('inti.gob.ar', 'Instituto Nacional de Tecnología Industrial (INTI)', 'organismo', 'propuesto',
  'Publicaciones técnicas públicas; respetar la licencia de cada documento.',
  'Organismo técnico nacional: ensayos, certificación y guías sobre seguridad y eficiencia de productos eléctricos.', 'claude'),
 ('editores-srl.com.ar', 'Editores SRL (revistas Ingeniería Eléctrica y Luminotecnia, publicación de la AADL)', 'medio', 'propuesto',
  'Contenido editorial con derechos: usar como referencia con cita y resúmenes propios, sin copiar textos. Incluye notas de APSE, AADL y fabricantes nacionales.',
  'Principal revista técnica argentina del sector: iluminación, historia, tendencias, herramientas, seguridad eléctrica y notas de fabricantes nacionales (Jeluz y otros).', 'claude'),
 ('ar.prysmian.com', 'Prysmian Argentina', 'fabricante', 'propuesto',
  'Fichas técnicas públicas del fabricante; citar el documento.',
  'Fichas de conductores fabricados en Argentina (cable unipolar, TPR, Afumex): base para contenidos sobre cables.', 'claude'),
 ('edutecne.utn.edu.ar', 'edUTecNe, editorial de la Universidad Tecnológica Nacional', 'otro', 'propuesto',
  'Publicaciones institucionales universitarias; respetar la licencia de cada libro.',
  'Material técnico universitario argentino (luminotecnia, instalaciones) para contenidos de profundidad alta.', 'claude')
ON CONFLICT (dominio) DO NOTHING;
