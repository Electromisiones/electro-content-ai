# Etapa 2 · Aprendizajes históricos

Aprobada el 2026-12-21, condicionada a cerrar antes los requisitos de seguridad (`seguridad-previa.md`).

Objetivo: transformar el historial de campañas guardado en Neon en conocimiento que la planificación editorial (WF03) pueda consultar. No es un reporte estadístico: cada aprendizaje queda en `ecai.memoria` con su evidencia y su nivel de confianza.

## Reglas de la etapa

- **Prohibido consultar PrestaShop**: ni su API, ni su base, ni las páginas de la tienda. Si hace falta un dato, se registra como pendiente y se pide autorización.
- Fuente principal: las 335 campañas y 200 métricas ya guardadas en `ecai`. No se repite la auditoría completa.
- OpenAI (vía WF00) clasifica y analiza; SQL calcula las métricas.
- Indicadores principales: **tasa de clic única** (clics únicos / entregados) y **tasa de baja** (bajas / entregados). La apertura sin proxy es secundaria; la apertura informada no se usa para comparar.
- Los ingresos atribuidos por Mailchimp **no** se usan como indicador hasta resolver moneda, estados de pedido y atribución (backlog B1 a B3).
- No se modifican contactos, campañas ni configuración de Mailchimp.
- Ejecuciones intensivas solo entre las 22:00 y las 06:00 (Buenos Aires), en lotes chicos y con pausas. La velocidad del ecommerce tiene prioridad absoluta.

## Componentes

| Componente | Qué hace |
|---|---|
| Migración 005 | `ecai.mc_clasificacion` (una fila por campaña y versión de prompt), `ecai.memoria.naturaleza` (hecho, hipótesis, conclusión) y la vista `ecai.v_campanas_rendimiento` con tasas por entregados y la era de la audiencia |
| Prompt `clasificacion.campana` v1 | Devuelve JSON con temática, categorías de producto, público, tipo de contenido, objetivo comercial, formato y señales del asunto. Rol clasificador (gpt-6-luna) |
| ECAI · WF02 · Clasificar campañas | Toma de Neon las campañas enviadas sin clasificar, de a 10, las pasa por WF00 y guarda el resultado. Idempotente por campaña y versión de prompt |
| ECAI · WF02 · Aprendizajes | Cruza clasificación y métricas en SQL (por temática, categoría, público, día y hora, frecuencia) y le pide al analista (gpt-6.2-sol) hechos, hipótesis y conclusiones con su evidencia. Guarda en `ecai.memoria` como `propuesta` |
| Informe ejecutivo | Aprendizajes, oportunidades de segmentación, temáticas con potencial y recomendaciones |

Frecuencia y horario de envío no necesitan IA: salen de `send_time` en SQL.

## Cómo se separan hechos, hipótesis y conclusiones

| Naturaleza | Criterio | Ejemplo |
|---|---|---|
| Hecho | Un número medido, sin interpretación | «Las campañas de climatización tuvieron una tasa de clic mediana de 1,2 % (n = 9)» |
| Hipótesis | Una relación posible con evidencia parcial o muestra chica | «Los asuntos con cuotas sin interés podrían generar más clics» |
| Conclusión | Patrón repetido, muestra suficiente y sin explicación alternativa obvia | Solo con n ≥ 8 por grupo, diferencia consistente en ambas eras |

Confianza: alta, media o baja según tamaño de muestra, consistencia entre eras y magnitud. Todo nace como `propuesta`; solo una persona puede confirmarlo.

## Eras de la audiencia

El 2026-07-08 se hizo una campaña de re-permiso: antes se enviaba a unas 56.000 direcciones con rebotes altos; después, a unas 14.000. Las tasas no son comparables entre eras, así que todo análisis se hace por era y se marca cuál usa.

## Costo estimado

Clasificar unas 200 campañas enviadas con gpt-6-luna: menos de US$ 0,10. Análisis con gpt-6.2-sol: menos de US$ 1. Muy por debajo del límite mensual de US$ 40.

## Límite de los datos

Hoy `ecai` guarda asunto, preheader, título, segmento, fechas y métricas, pero no el cuerpo de los emails. La clasificación por asunto y título es suficiente para temática y objetivo; el tipo de contenido y el formato quedan con confianza menor. Leer el texto de las campañas desde Mailchimp (no PrestaShop, solo lectura) mejoraría eso, pero requiere autorización porque la etapa pide trabajar solo con lo guardado en Neon.
