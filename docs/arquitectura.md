# Arquitectura de Electro Content AI · requisitos transversales

Este documento reúne los requisitos de arquitectura que atraviesan varias etapas. Las decisiones técnicas puntuales están en [decisiones/README.md](decisiones/README.md) y las funcionalidades futuras en [roadmap.md](roadmap.md).

## Principios vigentes

- n8n orquesta; la lógica determinista vive en funciones SQL del schema `ecai` en Neon (ADR-001).
- Toda llamada a OpenAI pasa por `ECAI · WF00 · OpenAI`, con presupuesto, versión de prompt y consumo registrados (ADR-002).
- Ninguna campaña se envía sin aprobación humana. Mailchimp en solo lectura hasta que se apruebe lo contrario (ADR-006).
- El ecommerce tiene prioridad absoluta: ningún proceso de ECAI consulta PrestaShop (API, base de datos ni páginas) sin autorización expresa.

## Gestión dinámica de parámetros

**Pedido por Gustavo el 2026-12-24.** Requisito de arquitectura para la etapa de herramientas y agentes. No se implementa en la etapa actual.

### Qué debe permitir

1. Modificar los parámetros estratégicos y editoriales **sin editar workflows ni código**.
2. Recibir **instrucciones en lenguaje natural** (por ejemplo, «en marzo priorizá protección eléctrica para electricistas»), que el sistema traduce a una propuesta de cambio estructurada.
3. Aplicar cambios **permanentes, temporales** (con fecha de inicio y fin) o **específicos de una campaña**.
4. Configurar prioridades temáticas, públicos, frecuencia, tono, formatos y distribución de contenidos (por ejemplo, la mezcla 50 % educación / 20 % comunidad / 30 % comercial, que sigue siendo una hipótesis configurable).
5. **Versionar** cada configuración y conservar el historial completo: quién propuso el cambio, quién lo aprobó, cuándo y por qué.
6. **Comparar resultados antes y después** de cada cambio, usando las métricas de la etapa de medición (clics únicos y bajas como KPI principales).
7. **Recuperar** cualquier configuración anterior.
8. Exigir **aprobación humana para los cambios estratégicos**. Los ajustes operativos menores pueden tener aprobación simplificada si Gustavo lo define.
9. Cuando un cambio afecta contenidos en **borrador**, adaptarlos automáticamente. Cuando afecta contenidos **ya aprobados**, adaptarlos y **volver a pedir aprobación** antes de usarlos.

### Límite para la IA

La IA puede **recomendar** cambios a partir de los resultados, con la evidencia que los respalda. **No puede modificar la estrategia por su cuenta.** Toda recomendación queda como propuesta hasta que una persona la apruebe.

### Diseño propuesto (a validar en la etapa siguiente)

- **Tabla de parámetros versionada** en `ecai` (`parametros_estrategia`): clave, valor estructurado (JSON), alcance (`global`, `temporal`, `campana`), vigencia desde/hasta, campaña asociada, versión, estado (`propuesto`, `aprobado`, `vigente`, `reemplazado`, `revertido`), autor, aprobador y motivo. Nada se borra: un cambio crea una versión nueva.
- **Resolución por precedencia:** campaña > temporal vigente > global. Una función SQL (`ecai.parametros_vigentes(fecha, campana)`) devuelve la configuración efectiva; los workflows y agentes solo leen esa función, nunca valores escritos en el código.
- **Instrucciones en lenguaje natural:** un agente intérprete convierte el texto en una propuesta estructurada, muestra el antes y el después y la deja en estado `propuesto`. Solo se aplica al aprobarse.
- **Clasificación del cambio:** estratégico (públicos, mezcla de contenidos, prioridades, tono) siempre con aprobación humana; operativo (por ejemplo, horario de envío dentro de una ventana ya aprobada) según la regla que defina Gustavo.
- **Impacto sobre contenidos:** cada contenido guarda la versión de parámetros con la que se generó. Al cambiar la configuración, los borradores afectados se marcan para regenerar y los aprobados vuelven a `pendiente_de_aprobacion` con el motivo.
- **Antes y después:** cada versión de parámetros queda asociada a las campañas que usaron esa versión, para comparar resultados por versión con la misma lógica de medición.
- **Reversión:** volver a una versión anterior crea una versión nueva con el valor viejo (queda registrado), con la misma aprobación que cualquier cambio estratégico.

## Decisiones de Gustavo del 2026-12-29 (aprobación de la Etapa 3)

- **Arquitectura híbrida:** agentes ReAct para investigación, planificación y análisis; workflows determinísticos para cálculos, permisos, aprobaciones, costos y operaciones. Un agente nunca decide sus propios permisos.
- **Seis agentes:** Investigador (nuevo, separado del Redactor: investiga temas y descubre oportunidades, tendencias, lanzamientos y necesidades; entrega dossiers con evidencia, fuentes, oportunidades, productos relacionados y propuestas), Estratega, Planificador, Redactor, Revisor y Analista.
- **Fuentes aprobadas inicialmente:** AEA, IRAM, Schneider Electric, Siemens, ABB, Cambre, Steck, Genrod y Ledvance, respetando licencias. El Investigador puede proponer fuentes nuevas para aprobación. Google Trends y otras fuentes de tendencias quedan como herramientas futuras.
- **Reutilizar:** Qdrant, Neon, resultados de los workflows de afinidad y herramientas existentes compatibles con las restricciones.
- **Parámetros versionados:** además de lo anterior, modelos de IA, objetivos de rendimiento, límites de frecuencia por contacto y presupuestos por agente.
- **Aprobaciones:** Gustavo es por ahora el único aprobador de estrategia, calendario y contenidos; la arquitectura admite sumar aprobadores y responsables técnicos. Toda aprobación queda vinculada a la versión exacta (huella) del contenido. Los contenidos de seguridad eléctrica, normativa o dimensionamiento requieren revisión técnica humana antes de publicarse.
- **Interfaz:** una interfaz sencilla para ingresar ideas en lenguaje natural, modificar parámetros, revisar propuestas, pedir cambios y aprobar, sin entrar a n8n.
- **Conocimiento histórico:** orientativo; nunca se convierte en regla editorial obligatoria sin aprobación humana (migración 015, columna `memoria.uso`).
- **Presupuesto:** US$ 5 para las pruebas de la etapa; corte preventivo mensual de US$ 18.

Propuesta técnica de herramientas: https://claude.ai/artifact/3kcNxENgSK6dLdHpiG1Bj4

## Decisiones de Gustavo del 2026-12-30 (versión 2 de los correos)

- **Parámetros independientes:** sección editorial, público, nivel técnico y objetivo se configuran por separado. Ninguna sección es exclusiva de un público. Cada una de las 9 secciones tiene identidad, tono, propósito y formatos propios.
- **Vinculación con el negocio configurable:** productos, categorías, documentación, videos, capacitaciones, asesores o artículos. No todo contenido educativo lleva productos ni promociones.
- **Corrección automática:** hasta 2 rondas, US$ 0,40 por contenido, umbral editorial 4 de 5. Si una observación no se resuelve por falta de evidencia, el ciclo se corta y pasa a revisión humana, sin inventar información y sin permitir la publicación.
- **17 parámetros dinámicos** (identidad de secciones, público, nivel, extensión, creatividad, profundidad, intensidad comercial, llamado a la acción, visuales, mezcla, prioridades, frecuencia, objetivos, criterios de evaluación, fuentes, modelos, límites). Son permanentes, temporales o de campaña, versionados, recuperables y comparables. La IA recomienda y no decide.
- **Academia Electro Misiones** como parte del ecosistema (contexto estratégico; sin integración por ahora): ver [roadmap.md](roadmap.md#academia-electro-misiones).
- **Objetivo estratégico:** no es automatizar Mailchimp, sino hacer de Electro Misiones un referente nacional en electricidad, con un ecosistema de contenidos, conocimiento, capacitación y relaciones comerciales que aprende y mejora.
- Plan de las fases C y D: [etapa-3/plan-fases-c-d.md](etapa-3/plan-fases-c-d.md).
