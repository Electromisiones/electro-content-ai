# Etapa 3 · Plan de implementación de las fases C y D

**Estado:** propuesto el 2026-12-30, espera la aprobación de Gustavo antes de ejecutarse.
**Origen:** mensaje de Gustavo del 2026-12-30 (10:10, hora de Buenos Aires), que aprobó la versión 2 de los correos y pidió avanzar con la Fase C y luego con la Fase D.

## Decisiones que este plan toma como base

- Quedan aprobadas como hipótesis modificables la extensión de emails (150–250 / 250–400), la de artículos (450–900) y los límites de corrección (2 rondas, US$ 0,40 por contenido, umbral editorial 4 de 5).
- La sección editorial, el público, el nivel técnico y el objetivo pasan a ser **parámetros independientes**. Electro Aprende no es exclusivo de consumidores ni Electro Lab de profesionales. Cada una de las 9 secciones tiene identidad, tono, propósito y formatos propios.
- La vinculación con el negocio es configurable. Puede ser con productos, categorías, documentación, videos, capacitaciones, asesores o artículos. Un contenido educativo puede no llevar ninguna.
- Si una observación no se puede resolver por falta de evidencia, el ciclo se corta y la observación pasa a revisión humana. No se inventa información y el contenido queda bloqueado para publicar.
- La Academia Electro Misiones entra como contexto estratégico. No se integra ni se consulta de forma automática.
- No se sigue puliendo el contenido de los dos correos del prototipo.
- Siguen vigentes todas las restricciones:
  - sin PrestaShop, ni directo ni indirecto;
  - sin carga sobre el ecommerce;
  - Mailchimp solo en lectura;
  - sin cambios en los contactos;
  - nada se envía ni se publica;
  - de AEA solo las fichas públicas;
  - revisión técnica humana obligatoria;
  - tope de US$ 5.

## Fase C · Que los agentes usen de verdad los parámetros

**Objetivo:** que ningún criterio editorial o estratégico quede escrito en los prompts o en los workflows. Los agentes leen todo de `ecai.parametros_vigentes`, y una prueba demuestra que cambiar un parámetro cambia el resultado.

### C1. Registrar las aprobaciones del 30/12

`editorial.extension_articulo` y `correccion.limites` pasan a vigentes, aprobados por Gustavo. `editorial.secciones_identidad` queda **rechazado**, porque ataba cada sección a un público, y lo reemplaza C2.

### C2. Modelo independiente de sección, público, nivel y objetivo

Parámetros nuevos:

- `editorial.secciones`: las 9 secciones con propósito, identidad, tono, formatos recomendados, bloque de la mezcla y advertencias (por ejemplo, Electro Lab no inventa ensayos).
- `editorial.publicos`: consumidor final, electricistas e instaladores, profesionales técnicos y empresas, cada uno con necesidades y lenguaje.
- `editorial.niveles_tecnicos`: inicial, intermedio y avanzado.
- `estrategia.objetivos`: educar, construir autoridad, comunidad, conversión e **inscripción a capacitaciones**, entre otros.

Un pedido de contenido se arma combinando sección, público, nivel y objetivo. Una función SQL valida la combinación y avisa si no tiene sentido, pero no la impone.

Las identidades de Electro Aprende y Electro Lab ya existen. Para las 7 secciones restantes, la IA redacta una propuesta que queda como `propuesto` hasta que Gustavo la apruebe.

### C3. Los 17 parámetros que pidió Gustavo

Pasan a ser parámetros versionados, con alcance permanente, temporal o de campaña.

| Qué pidió | Clave | Estado actual | Quién lo usa |
|---|---|---|---|
| Identidad y tono de cada sección | `editorial.secciones` | nuevo | redactor y revisor editorial |
| Público objetivo | `editorial.publicos` | nuevo | investigador, redactor y revisor |
| Nivel técnico | `editorial.niveles_tecnicos` | nuevo | redactor y revisor |
| Extensión | `editorial.extension_email` y `editorial.extension_articulo` | ya existe | redactor y control de palabras |
| Creatividad | `editorial.creatividad` (escala 1–5) | nuevo | redactor (los modelos gpt-6 no aceptan temperatura, así que se traduce en instrucciones) |
| Profundidad | `editorial.profundidad` (escala 1–5) | nuevo | investigador y redactor |
| Intensidad comercial | `negocio.intensidad_comercial` (0 ninguna a 3 alta) | nuevo | redactor y revisor editorial |
| Tipo de llamado a la acción | `negocio.llamados_accion` | nuevo | redactor |
| Recursos visuales | `editorial.recursos_visuales` | nuevo | redactor |
| Distribución educación / comunidad / comercial | `estrategia.mezcla` (hoy `estrategia.mezcla_objetivo` en `ecai.config`) | se migra | planificador (Fase E) |
| Prioridades temáticas | `estrategia.prioridades_tematicas` | nuevo | investigador y planificador |
| Frecuencia de comunicación | `estrategia.frecuencia` | nuevo | planificador (Fase E) |
| Objetivos de marketing | `estrategia.objetivos` | nuevo | todos los agentes |
| Criterios y ponderaciones de evaluación | `revision.dimensiones` con pesos | se amplía | revisores |
| Fuentes de investigación autorizadas | `fuentes.autorizadas` (refleja `ecai.fuente_dominios`, con historial) | se amplía | T5 e investigador |
| Modelos de IA | `ia.modelos_por_rol` (hoy en la configuración de roles) | se migra | WF00 OpenAI |
| Límites de costos e iteraciones | `correccion.limites` y `presupuesto.*` | ya existe | workflow de corrección y WF00 |

La mezcla y la frecuencia se cargan y se versionan ahora, pero su efecto recién se puede probar cuando exista el planificador.

### C4. Contexto único por pedido y huella

Una función `ecai.encargo_contexto(seccion, publico, nivel, objetivo, campana, fecha)` devuelve la configuración efectiva, con precedencia campaña > temporal > global, y su huella.

Los prompts pasan a una versión 3 sin criterios fijos: reciben ese contexto. Cada versión de contenido guarda la huella de los parámetros con la que se generó. Así se pueden comparar resultados entre estrategias y saber qué borradores regenerar cuando cambia la configuración.

### C5. Derivación a revisión humana por falta de evidencia

El revisor técnico marca cada hallazgo como `resoluble_con_fuentes` o `requiere_evidencia_externa`.

Ante el segundo caso, el ciclo se detiene en esa ronda y el contenido pasa a `derivado_revision_humana`, con la observación pendiente. Mientras esa observación siga abierta, `contenido_decidir` no permite aprobarlo. Esto se prueba con el caso real de la descarga eléctrica.

### C6. Vinculación con el negocio y Academia (sin integraciones)

El redactor puede proponer vinculaciones con una justificación y solo si la intensidad comercial y el objetivo lo permiten. Los tipos son producto, categoría, documentación, video, capacitación, asesor y artículo.

En esta fase:

- **Productos y categorías:** se proponen como «a definir» y se marcan con qué buscar. No se consulta PrestaShop. Cuando llegue la exportación del catálogo, o si Gustavo autoriza leer la copia de productos en Neon, se completan.
- **Capacitaciones:** el destino es la URL pública de la Academia (categoría 41), cargada como valor de parámetro. No se lee la Academia. El investigador agrega al dossier un campo de **oportunidad de capacitación** cuando un tema muestra interés suficiente.
- **Asesores:** el llamado a la acción usa un texto genérico de contacto, configurable.

### C7. Pruebas de aceptación de la Fase C

1. **Pruebas SQL (sin costo):** precedencia campaña > temporal > global, reversión, que la estrategia no quede vigente sin aprobación, y que no se pueda aprobar un contenido con observaciones derivadas.
2. **Pruebas de efecto (con IA):** se genera un mismo tema con configuraciones distintas y se verifica que el resultado cambie en la dirección esperada:
   - Electro Aprende para electricistas, frente a Electro Aprende para consumidores;
   - intensidad comercial 0, frente a 2 con vinculaciones;
   - un parámetro temporal que pisa al global solo dentro de su vigencia;
   - un parámetro de campaña.
   Cada versión tiene que registrar su huella.
3. **Auditoría:** una búsqueda en prompts y workflows confirma que no quedan criterios editoriales escritos fijos.
4. **Derivación:** el caso de la descarga termina en `derivado_revision_humana` sin pasar por más rondas.

**Costo estimado:** entre US$ 0,80 y 1,20. El gasto de la etapa quedaría cerca de US$ 2,3 de los 5.

## Fase D · Interfaz de gestión

**Objetivo:** que Gustavo maneje ECAI sin entrar a n8n ni depender de Claude Code para cambios editoriales o estratégicos.

### Forma propuesta

Una página web privada servida por n8n, protegida con usuario y contraseña. Lee y escribe en Neon solo a través de las funciones SQL existentes, que ya validan permisos, aprobaciones y huellas. La página no guarda secretos.

### Pantallas

1. **Inicio:** estado general, pendientes de aprobación, gasto del mes y de la etapa.
2. **Ideas e instrucciones:** Gustavo escribe en lenguaje natural, por ejemplo «en marzo priorizá protección para electricistas». Un agente intérprete (gpt-6.2-sol) lo convierte en una propuesta estructurada con el antes y el después. Nada se aplica sin aprobación.
3. **Parámetros:** vigentes y propuestos, historial por versión, comparación entre versiones, cambios permanentes, temporales o de campaña, y reversión.
4. **Calendario editorial:** contenidos por fecha y estado. Se completa cuando exista el planificador (Fase E).
5. **Contenidos:** email, artículo, visuales, fuentes, revisiones técnica y editorial, y rondas. Tiene botones para pedir cambios, aprobar o rechazar, siempre atados a la versión exacta. Lo que requiere revisión técnica muestra el bloqueo.
6. **Aprendizajes:** memoria del sistema, separando hechos, correlaciones e hipótesis y marcando cuáles son solo orientativos.
7. **Resultados y costos:** consumo por modelo, agente y workflow. A futuro, resultados por versión de estrategia.

### Subfases

- **D1, solo lectura:** inicio, contenidos, parámetros, aprendizajes y costos.
- **D2, acciones:** aprobar, rechazar, pedir cambios, modificar y revertir parámetros.
- **D3, lenguaje natural:** el intérprete de ideas e instrucciones.

### Seguridad

- Acceso con usuario y contraseña definidos por Gustavo en n8n, nunca en el código.
- Todas las escrituras pasan por funciones SQL con registro.
- Solo un aprobador registrado puede aprobar.
- Ningún botón envía ni publica.

Para usarse, la página necesita un workflow **activo**. Por eso se construye y se prueba desactivada, y se activa solo con el visto bueno de Gustavo.

**Costo estimado:** menor a US$ 0,30 en pruebas. Solo el intérprete usa IA.

## Academia Electro Misiones · contexto estratégico y roadmap

- **Qué es:** https://academia.electromisiones.com.ar/course/index.php?categoryid=41. La categoría 41 contiene las capacitaciones abiertas al público. El resto de la Academia es capacitación interna de colaboradores, no se usa como contenido público y nunca se cita en materiales externos.
- **Rol en la estrategia:**
  - fuente potencial de conocimiento técnico autorizado;
  - fuente de ideas;
  - destino de llamados a la acción, en el recorrido correo → artículo → capacitación;
  - herramienta de posicionamiento, fidelización y comunidad;
  - fuente de oportunidades para crear capacitaciones nuevas.
- **Ahora:** contexto en la memoria de los agentes, el objetivo configurable «inscripciones a capacitaciones», la URL pública como destino de llamados a la acción y el campo de oportunidad de capacitación en el dossier.
- **Más adelante, con aprobación:**
  - lectura del catálogo público de cursos;
  - indicadores de inscripción, participación y finalización, con permisos y consentimiento.
  
  Antes hay que resolver una cuestión de seguridad: el dominio `electromisiones.com.ar` hoy está bloqueado como fuente, y la Academia es un subdominio. Habría que habilitarla expresamente, solo para la categoría pública.

## Fase E (después de D)

- Agentes restantes: estratega, planificador y analista.
- Calendario editorial real con mezcla y frecuencia.
- Afinidad.
- Tendencias.
- Vinculación con productos cuando haya catálogo autorizado.

## Qué necesita decidir Gustavo

1. Aprobar este plan, o ajustarlo.
2. Confirmar que la interfaz sea una página privada servida por n8n con usuario y contraseña, y quién más tendría acceso además de él.
3. Para productos relacionados: esperar la exportación del catálogo o autorizar la lectura de la tabla de productos ya copiada en Neon. Mientras tanto, se proponen como «a definir».
