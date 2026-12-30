# Roadmap · funcionalidades documentadas para etapas futuras

Este archivo guarda funcionalidades pedidas y aprobadas como idea, que **no se implementan todavía**. Cada una indica en qué etapa se retoma y qué datos necesita.

## Análisis de brechas de comunicación

- **Pedido por:** Gustavo, 2026-12-21.
- **Estado:** documentado. No implementar hasta la etapa de planificación estratégica (WF03), con aprobación explícita.
- **Restricción vigente:** sin acceso a PrestaShop (API, base de datos ni páginas del ecommerce). El surtido sale de una exportación del catálogo que entrega Gustavo.

### Objetivo

Mostrar dónde lo que comunicamos se aparta de lo que vendemos, de lo que queremos comunicar y de lo que le interesa a nuestro público. También debe mostrar qué temas nunca exploramos. Sirve para planificar, no para repetir el historial.

### Las seis capas que se comparan

| Capa | Qué mide | Fuente prevista |
|---|---|---|
| 1. Composición del surtido | Cuántos productos y marcas hay por categoría y subcategoría de la taxonomía v2 | Exportación del catálogo con rubros, líneas, productos y marcas, cargada en Neon y mapeada con `ecai.catalogo_mapa` |
| 2. Distribución histórica de contenidos | Qué parte de las campañas pasadas cayó en cada categoría, sección inferida, objetivo, formato y nivel técnico | `ecai.mc_clasificacion_v2`, una vez aprobada la clasificación de las 335 |
| 3. Distribución estratégica deseada | Mezcla objetivo por bloque y sección | `ecai.config` → `estrategia.mezcla_objetivo` (50/20/30, hipótesis configurable) más las prioridades que defina Gustavo |
| 4. Intereses de los públicos | Afinidad por categoría y marca, perfiles y comportamiento declarados | Etiquetas y segmentos de Mailchimp ya guardados (`ecai.mc_estructura`), incluidas las etiquetas de los workflows de afinidad (solo lectura) y `ecai.mc_declarado_v2` |
| 5. Rendimiento por temática | Clics únicos y bajas (KPI principal) y aperturas (secundario) por categoría, sección, formato y público | `ecai.v_campanas_rendimiento` cruzada con la clasificación v2. Los ingresos de Mailchimp no son confiables y no se usan |
| 6. Oportunidades no exploradas | Categorías, secciones, formatos y perfiles con surtido o interés pero sin historial de comunicación | Diferencia entre las capas 1, 3 y 4 por un lado y la capa 2 por el otro |

### Principio clave: sin historial no significa sin potencial

Una temática que nunca comunicamos no tiene datos de rendimiento. Eso **no** prueba que tenga poco potencial. Por eso el análisis:

- marca esas temáticas como **«sin evidencia histórica»** y nunca les asigna rendimiento bajo;
- calcula el rendimiento solo con un mínimo de campañas comparables, y en cualquier otro caso dice que la muestra es insuficiente;
- compara cada temática con campañas del mismo objetivo (una nota educativa no se compara por ventas con una promoción);
- aclara que el historial fue mayormente promocional, con el porcentaje real, para que ningún resultado se tome como regla general;
- convierte cada oportunidad en una **hipótesis con KPI y experimento propuesto** (por ejemplo, 2 envíos de prueba a un segmento), no en una conclusión.

### Resultado esperado (cuando se implemente)

1. Una tabla por subcategoría con las seis capas lado a lado. La brecha se calcula en puntos porcentuales entre surtido, historial, mezcla deseada e interés.
2. Una lista priorizada de oportunidades editoriales, cada una con la evidencia de cada capa, su nivel de confianza y la sección editorial sugerida.
3. Alertas cuando el calendario propuesto se desvía más de 10 puntos de la mezcla deseada (tolerancia guardada en `estrategia.mezcla_objetivo`).
4. Todo queda registrado en `ecai.memoria` como hecho, hipótesis o conclusión, con su fuente.

### Dependencias antes de empezar

- Exportación del catálogo (Gustavo la está consiguiendo), para validar también domótica, media tensión e iluminación industrial y pública. Hoy esas cuatro figuran como `a_validar_surtido`.
- Aprobación y clasificación de las 335 campañas con la taxonomía v2.
- Precisión real de la clasificación medida con `ecai.v_precision_v2`, y un conjunto de referencia validado por Gustavo.
- Aprobación de la etapa de planificación estratégica.

## Fuentes externas para contenido educativo (aprobado el 2026-12-23)

**Estado:** aprobado por Gustavo; se implementa en la etapa de planificación estratégica.

El historial de Mailchimp es casi todo promocional, así que no alcanza para desarrollar ni evaluar las secciones educativas. Gustavo aprobó incorporar fuentes externas (normativa, fabricantes, material técnico de referencia) con una regla:

- El conocimiento externo se guarda con `fuente_conocimiento = 'fuente_externa'` en `ecai.memoria` y nunca se mezcla con lo aprendido de nuestras campañas (`campanas_propias`). La columna y la regla quedaron en la migración 012 (`contenido_educativo.fuentes_externas` en `ecai.config`).
- Cada contenido educativo cita su fuente y se revisa antes de publicarse. No se inventan datos técnicos ni pruebas de producto.

## Gestión dinámica de parámetros estratégicos y editoriales (pedido el 2026-12-24)

- **Pedido por:** Gustavo, 2026-12-24.
- **Estado:** documentado como requisito de arquitectura ([arquitectura.md](arquitectura.md#gestión-dinámica-de-parámetros)). No interrumpe la etapa actual; se construye junto con las herramientas y agentes de la etapa siguiente.
- **Resumen:** los parámetros de la estrategia y de la línea editorial (prioridades temáticas, públicos, frecuencia, tono, formatos, distribución de contenidos) se cambian sin tocar workflows ni código, también con instrucciones en lenguaje natural, de forma permanente, temporal o solo para una campaña. Todo cambio queda versionado, se puede comparar y revertir, y los cambios estratégicos requieren aprobación humana. La IA puede recomendar cambios a partir de los resultados, pero nunca modificar la estrategia por su cuenta.

## Academia Electro Misiones

- **Pedido por:** Gustavo, 2026-12-30.
- **Estado:** contexto estratégico. **No** integrar ni consultar la Academia de forma automática todavía.
- **Sección pública:** https://academia.electromisiones.com.ar/course/index.php?categoryid=41. El resto es capacitación interna de colaboradores y no se usa como contenido público.
- **Roles:**
  - fuente de conocimiento técnico autorizado;
  - fuente de ideas educativas;
  - destino de llamados a la acción (correo → artículo ampliado → capacitación);
  - posicionamiento, fidelización y comunidad;
  - detección de temas para nuevas capacitaciones, propuestas por el investigador;
  - canal complementario de la estrategia editorial.
- **Objetivo configurable:** inscripciones a capacitaciones.
- **A futuro, con aprobación:**
  - indicadores de inscripción, participación y finalización;
  - intereses de los públicos a partir de la Academia, respetando permisos y consentimiento.
  
  Para leer la Academia hay que habilitar expresamente ese subdominio, porque `electromisiones.com.ar` está bloqueado como fuente.

## Vinculación con el negocio (pedido el 2026-12-30)

Productos relacionados, categorías del ecommerce, documentación descargable, videos, capacitaciones, consultas a asesores y artículos complementarios, siempre según `negocio.intensidad_comercial`. Sin acceso a PrestaShop. Los productos se completan con la exportación del catálogo o con una lectura autorizada de la copia en Neon.

## Interfaz de gestión (Fase D)

Página privada para proponer ideas en lenguaje natural, dar instrucciones, modificar parámetros, ver el calendario, revisar, pedir cambios, aprobar o rechazar, y consultar aprendizajes, resultados y costos. Plan en [etapa-3/plan-fases-c-d.md](etapa-3/plan-fases-c-d.md).
