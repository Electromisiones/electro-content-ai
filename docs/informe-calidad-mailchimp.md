# Informe de calidad de datos · Mailchimp y PrestaShop

Fuente: WF01, corridas 16900 y 16904 del 2026-12-21, en solo lectura. No se leyeron miembros ni datos personales.

## 1. Lo que hay hoy

**Audiencia.** Una sola: «Electro Misiones WEB» (`c1b7316800`), creada el 09/05/2023, con doble opt-in. 14.307 suscriptos, 806 bajas y 614 direcciones limpiadas por rebote.

**Estructura.**

| Elemento | Cantidad | Detalle |
|---|---|---|
| Grupos de interés | 6 categorías, 5 intereses | Empresas (1.322), leads cybermonday (322), Electricistas (32), recordatorio capacitación Ezviz (5), Admin (1). La categoría «Abandonaron el carrito» no tiene intereses. |
| Segmentos guardados | 26 | 8 con 0 miembros (por ejemplo, «Carrito abandonado» y los cinco de rango de edad). Los mayores: abrieron en 3 meses (9.793), no abrieron (7.549). |
| Etiquetas | 62 | Las del workflow de afinidad están vivas: Electricidad-Iluminación 499, Tecnología 466, Hogar 377, Herramientas 276; ciclo de vida: Perdido 1.523, Nuevo 156, Sin compras 112, En riesgo 100, Recurrente 98, VIP 3. Unas 24 tienen 0 miembros. |
| Campos | 15 | Incluyen DNI, celular, dirección y localidad (datos personales: ECAI no los lee). No hay un campo de perfil profesional / consumidor. |

**Campañas.** 335 en total: 199 enviadas, 75 pausadas, 54 borradores, 6 automatizaciones en curso y 1 cancelada. Por tipo: 241 regulares, 82 de automatización y 12 pruebas A/B. Envíos regulares por año: 94 en 2024, 59 en 2025 y 41 en 2026 (unos 3,4 por mes).

**Rendimiento de los últimos 12 meses (mediana).** Apertura 24,9 %, clic 0,95 %, baja 0,13 %, rebote duro 0,15 %. Sin las aperturas automáticas de Apple Mail, la apertura real ronda el 13 %.

**Sincronización PrestaShop → Mailchimp.** La tienda «Electro Misiones S.A.» (PrestaShop, ARS) está conectada y al día. El último pedido sincronizado es de hoy a las 06:19.

| Dato | Valor |
|---|---|
| Productos | 12.193 |
| Clientes de la tienda | 55.774 |
| Pedidos | 15.517 |
| Carritos | 9.359 |
| Reglas de promoción | 1.168 |
| Pedidos de los últimos 1000 | del 06/11 al 21/12, unos 22 por día |

## 2. Problemas detectados

| # | Problema | Gravedad | Evidencia | Impacto |
|---|---|---|---|---|
| P1 | Los ingresos de los reportes vienen en USD y la tienda en ARS | Alta | Las 200 métricas dicen USD; los pedidos, ARS. Total atribuido en 12 meses: US$ 2.176. | Los ingresos de Mailchimp no se pueden usar como KPI en pesos sin la tasa que aplica Mailchimp. Para ingresos hay que sumar pedidos en ARS. |
| P2 | Atribución de ventas muy baja | Alta | Solo 20 de los últimos 1000 pedidos (2 %) traen campaña asociada. 21 de 41 campañas tienen algún ingreso. | Medir el email por ingresos lo subestima. Hace falta UTM + GA4 o la cookie de Mailchimp en PrestaShop. |
| P3 | Estado de pago casi siempre «pending» | Media | Últimos 1000 pedidos: 775 pending, 150 paid, 68 cancelled, 7 refunded. | Si el módulo no mapea bien los estados, las automatizaciones de poscompra y los segmentos de compradores pueden fallar. Revisar el mapeo de estados en el módulo de PrestaShop. |
| P4 | Aperturas infladas por Apple Mail | Media | 0c6138ce43: 22,1 % de apertura informada contra 10,1 % sin proxy. | La tasa de apertura no sirve para comparar asuntos. KPI principal: clics y apertura sin proxy (ya queda guardada en `datos`). |
| P5 | La mayoría de los envíos van a toda la audiencia | Media | 30 de 41 campañas de los últimos 12 meses. | Desaprovecha las etiquetas de afinidad y ciclo de vida que ya existen. |
| P6 | Historial con rebotes altos antes de la limpieza | Media | Sep-2025: 6.262 rebotes duros (10 %); feb–mar 2026: unos 1.300 por envío. Tras el re-permiso del 08/07/2026 la audiencia pasó de ~56.000 a ~14.000 envíos. | Las medianas de 12 meses mezclan dos audiencias distintas. Para comparar, usar solo desde agosto de 2026. |
| P7 | Sin marca de perfil profesional / consumidor final | Media | No hay campo; existe el interés y la etiqueta «Empresas» (1.264–1.322) y «Electricistas» (32). | Limita la sección editorial para profesionales. El hallazgo automático `sin_campo_perfil` es parcial: hay señales en grupos y etiquetas. |
| P8 | Etiquetas y segmentos residuales | Baja | 7 etiquetas `TEST_*` con 2 o 3 contactos reales; unas 24 etiquetas y 8 segmentos vacíos; la categoría «Abandonaron el carrito» sin intereses. | Ruido para el planificador. Limpieza manual sugerida (ECAI no la hará: no modifica contactos). |
| P9 | Nombres de seguimiento de Google Analytics automáticos | Baja | `utm_campaign` como `EMAIL_CAMPAIGN_2026_12_11_05_34`. | En GA4 no se reconoce qué campaña es cuál. |
| P10 | 2 campañas recientes sin seguimiento e-commerce | Baja | `ecomm360` desactivado. | Ventas no atribuidas en esas campañas. |

## 3. Oportunidades

1. **Segmentar con lo que ya existe.** Las etiquetas de afinidad (1.618 asignaciones) y de ciclo de vida (1.992) permiten versiones por sección editorial sin tocar contactos. Es la base de WF05.
2. **Carrito abandonado.** Hay 9.359 carritos sincronizados, pero el segmento «Carrito abandonado» y la categoría del mismo nombre están vacíos. Falta verificar si alguna de las automatizaciones existentes los usa. Es la oportunidad de ingresos más directa (requiere aprobación: implica envíos).
3. **Medición en pesos.** Calcular ingresos atribuidos desde los pedidos en ARS y tomar los de Mailchimp solo como referencia.
4. **Clientes que no son suscriptos.** La tienda tiene 55.774 clientes y la audiencia 14.307 suscriptos. Un formulario de suscripción en el checkout o la cuenta podría sumar contactos con consentimiento.
5. **Perfil profesional declarado.** Un campo o grupo «Soy profesional / Soy consumidor» en los formularios alimentaría las secciones técnicas.
6. **UTM con nombre.** Convención `ecai-{seccion}-{aaaammdd}` para que GA4 y Mailchimp hablen el mismo idioma.
7. **KPI de apertura sin proxy y clic** como métricas principales en WF07.

## 4. Límites de esta auditoría

- Se leen los 1000 pedidos más antiguos y los 1000 más recientes de 15.517. Las proporciones de pedidos son de esa muestra.
- No se leyeron miembros, así que no se mide superposición entre etiquetas ni calidad de cada contacto.
- Las automatizaciones (82 emails) se listan, pero su contenido y sus disparadores no se auditaron.
