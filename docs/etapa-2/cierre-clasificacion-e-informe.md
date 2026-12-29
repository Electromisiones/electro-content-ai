# Cierre de la clasificación de las 335 campañas e informe histórico (2026-12-29)

## Clasificación
- Taxonomía 2.2, prompt v7 (migraciones 013 y 014), gpt-6-luna.
- 335/335 campañas clasificadas en corrida 1 con la cola reanudable `ecai.mc_cola_clasificacion` (sin pendientes ni fallidas; reintentos automáticos por errores transitorios).
- Costo v7: US$ 0,3691 (1.398.745 tokens de entrada, 689.092 de salida; incluye las 40 clasificaciones de regresión).
- `mc_formato_heredar(7)`: 0 formatos heredados.
- Sin consultas a PrestaShop, sin imágenes ni enlaces del ecommerce, Mailchimp solo lectura.

## Revisión independiente
- Muestra `independiente_20b`: 20 campañas enviadas al azar, nunca usadas para ajustar reglas.
- Etiquetado a ciegas desde el texto (`revision/ciega_20_etiquetas.json`) y luego comparado con v7 (`revision/ciega_20_veredictos.json`); guardado en `ecai.mc_revision` con revisor `claude_ciego`.
- Precisión global 97% (188 correctos, 8 parciales, 2 incorrectos, 2 ambiguos sobre 200 campos). Campo más débil: línea de producto (87,5%).
- Limitación: la revisora también es una IA que conoce la taxonomía.

## Informe y propuesta
- Informe de inteligencia histórica: https://claude.ai/artifact/JAsUi6F3mjwfA34ZrVR243
- Propuesta de Etapa 3 (herramientas y agentes ReAct): https://claude.ai/artifact/KU5PBb8n3K24s8rivEnW6E
- Script del análisis: `revision/analisis_rendimiento.py` (lee las métricas exportadas desde Neon; 200 campañas enviadas, comparaciones con envíos de 5.000+ entregados).

## Estado de n8n al cierre
WF02 Clasificar, WF02 Leer contenido, util Inspección y util Migraciones desactivados; solo WF00 Vigilancia activo.

## Cierre (2026-12-29)
Gustavo aprobó el informe y cerró la Etapa 2. Observaciones documentadas en la sección «Observaciones de cierre» del informe: universo de cada CTR (200 enviadas vs 180 con 5.000+ entregados), profesión confirmada vs afinidad inferida, automatizaciones separadas (38 no analizadas), control de clics automatizados y criterios estadísticos (≈13.000 por grupo para detectar +50% sobre CTR 0,6%; ≈33.000 para +30%), revisión humana de 10 campañas pendiente. Conocimiento guardado en `ecai.memoria` (migración 015): 7 hechos y 8 correlaciones confirmados, 7 hipótesis, 3 recomendaciones y 3 conclusiones propuestas; todo `uso = 'orientativo'`.
