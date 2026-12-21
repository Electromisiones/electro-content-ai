# n8n, ECAI y la carga del ecommerce

Relevado el 2026-12-21 con información ya guardada (inventario de la Etapa 0 y ejecuciones de ECAI). No se consultó PrestaShop.

## ¿n8n comparte infraestructura con la tienda?

No. n8n corre en n8n Cloud (`ernst.app.n8n.cloud`), en servidores de n8n; la tienda corre en su propio hosting. Neon también es un servicio aparte. El procesamiento de n8n no consume CPU ni memoria de la tienda.

Lo que sí carga la tienda es **lo que n8n le pide**: cada workflow que llama al WebService de PrestaShop, a sus páginas o a un servidor MCP que consulta el catálogo usa recursos de la tienda.

## Qué hizo ECAI el 2026-12-21

Las dos corridas de WF01 (09:02 y 09:24, hora de Buenos Aires) y la validación (09:26) llamaron **solo a `api.mailchimp.com`**. La herramienta de lectura tiene una lista blanca que no permite otro dominio. Los datos de la tienda que aparecen en el informe vienen de la copia que Mailchimp ya tiene, no de PrestaShop. ECAI no hizo ninguna consulta a la tienda.

## Posibles fuentes de carga (hipótesis, sin verificar)

| Fuente | Por qué podría cargar la tienda | Cómo verificarlo sin tocar la tienda |
|---|---|---|
| Módulo Mailchimp de PrestaShop | Sincroniza pedidos, carritos y clientes desde la tienda (55.774 clientes, 9.359 carritos). Algunas versiones lo hacen en cada evento o con cron | Horario de los cron del módulo y sus logs (requiere acceso al hosting: pendiente de autorización) |
| Afinidad v2 (n8n, 03:15) | Lee pedidos y clientes del WebService | Historial de ejecuciones de n8n: duración y horario |
| Agentes de chat (Presto 10, Chat Electro Conectado) y MCP_Electro | Consultan el catálogo en horario comercial; MCP_Electro devolvió errores 520 el 2026-12-19, típicos de un servidor de origen sobrecargado | Historial de ejecuciones de n8n por hora |
| Envíos de campañas | Picos de visitas al enviar a 14.000 personas (unos 200 clics por campaña: poco) | Comparar horarios de envío con las horas de lentitud |
| Bots y rastreadores | Causa frecuente de lentitud en tiendas | Logs del hosting o del CDN (pendiente de autorización) |

## Próximos pasos

1. Después de las 22 h: leer el historial de ejecuciones de n8n (liviano, sin tocar la tienda) para ver qué workflows llaman a PrestaShop y a qué hora.
2. Pendiente de autorización: acceso de lectura a logs del hosting o CDN, y a la configuración del módulo Mailchimp.
3. ECAI programa toda tarea intensiva entre las 22:00 y las 06:00, en lotes de 10 con pausas.
