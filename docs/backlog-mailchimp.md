# Backlog de mejoras de Mailchimp

Independiente de las etapas de ECAI. Cada ítem que cambie Mailchimp, PrestaShop o sus módulos requiere autorización explícita. ECAI no los ejecuta por su cuenta.

| # | Mejora | Prioridad | Evidencia (auditoría 2026-12-21) | Qué hay que hacer | Quién |
|---|---|---|---|---|---|
| B1 | Corrección de moneda | Alta | Reportes en USD, tienda y pedidos en ARS | Revisar la moneda de la cuenta y de la tienda en Mailchimp; mientras tanto medir ingresos en ARS desde los pedidos | Gustavo (configuración) + ECAI (medición) |
| B2 | Mapeo de estados de pedidos | Alta | 775 de los últimos 1000 pedidos en «pending» | Revisar en el módulo Mailchimp de PrestaShop qué estados se envían como pagado, cancelado y reembolsado | Gustavo o quien administre el módulo |
| B3 | Atribución comercial | Alta | 2 % de los pedidos recientes con campaña | Verificar el seguimiento de clics del módulo (cookie `mc_cid`), activar ecommerce en todas las campañas y UTM con nombre (`ecai-{seccion}-{aaaammdd}`) para cruzar con GA4 | Gustavo + ECAI (convención UTM) |
| B4 | Limpieza de etiquetas de prueba | Media | 7 etiquetas `TEST_*` sobre contactos reales; unas 24 etiquetas y 8 segmentos vacíos | Quitar etiquetas `TEST_*`, archivar vacíos, completar o borrar la categoría «Abandonaron el carrito» | Gustavo (requiere tocar contactos) |
| B5 | Mejora de segmentación | Media | 30 de 41 envíos a toda la audiencia | Usar las etiquetas de afinidad y ciclo de vida; agregar un dato de perfil profesional / consumidor final en formularios | ECAI propone (WF05), Gustavo aprueba |
| B6 | Carrito abandonado | Media | 9.359 carritos sincronizados, segmento vacío | Verificar si alguna automatización los usa; si no, evaluar crearla | Gustavo decide |
| B7 | Medición sin aperturas de Apple | Baja | Apertura informada 22 % contra 10 % sin proxy | Reportar clic único y apertura sin proxy | ECAI (WF07) |
