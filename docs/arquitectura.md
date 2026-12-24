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
