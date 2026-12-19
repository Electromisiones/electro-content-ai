# Inventario de n8n (Etapa 0)

Relevado el 2026-12-19 con la API pública y el MCP de n8n. Sin secretos.

## Resumen

- 34 workflows previos a ECAI: 10 activos, 24 inactivos.
- 22 credenciales referenciadas por algún workflow. La API no lista las credenciales sin uso.
- Ningún componente previo de Electro Content AI.
- Neon (`neondb`, PostgreSQL 17): schemas `public` (tabla `productos`, `n8n_chat_histories`), `neon_auth` y un schema llamado literalmente `undefined` con `n8n_chat_histories` (lo creó algún nodo de memoria con el nombre de schema vacío; inofensivo, se puede limpiar).
- Qdrant: colecciones `star_charts` (PDFs de promociones), `prueba` y `bitrix-docs`. **No hay base de conocimiento técnico.**

## Activos

| Workflow | Disparador | Relevancia ECAI |
|---|---|---|
| Afinidad - Sincronización nocturna PrestaShop → Bitrix (v2) | 03:15 diario | Alta: base de WF05 |
| Afinidad - Mailchimp ↔ Bitrix | 03:45 diario | Alta: engagement |
| Bitrix → Google Sheet · Ventas chat | Diario | Baja |
| Boletin | 10:00 lun–vie | Ninguna; **falla todos los días** |
| Presto 10 - Agente | WhatsApp | Ninguna; con errores el 2026-12-19 |
| Chat Electro Conectado | Chat + webhook | Patrón de agente reutilizable |
| SarcasticBot | Webhook | Ninguna; candidato a desactivar |
| Cierre validaciones Mobbex · Validacion de Pedidos · Entregado Bitrix | Hora / webhooks | Ninguna (no tocar) |

## Credenciales relevantes para ECAI

| Credencial | Tipo | Uso en ECAI |
|---|---|---|
| Postgres account 3 | postgres (Neon, `neondb_owner`) | Schema `ecai` |
| QdrantApi Electro | qdrant | RAG (Etapa 3) |
| PrestaShop WebService (lectura) | httpBasicAuth | Catálogo (Etapa 3) |
| OpenAi account | openAiApi | WF00 hasta tener `OpenAI ECAI` |
| ai@electro.com.ar | smtp | Avisos de error |
| Mailchimp ECAI (lectura) | httpBasicAuth | WF01 (creada por Gustavo) |

Faltan: GA4, búsqueda web, Bitrix como credencial, roles de base con permisos mínimos.

## Configuración de afinidad (reutilizable en WF05)

- Ventana 18 meses, semivida 6; 10 puntos por compra, 5 por carrito; umbral 5.
- Segmentos RFM: Sin compras, Nuevo, Recurrente, VIP (≥3 pedidos y percentil 90), En riesgo (180 días), Perdido (365 días).
- Grupos: Electricidad-Iluminación, Hogar, Herramientas, Tecnología.
- Campos Bitrix `UF_CRM_EM_AF_LISTA`, `UF_CRM_EM_SEGMENTO`, `UF_CRM_EM_MC_ESTADO`, `UF_CRM_EM_MC_RATING`, `UF_CRM_EM_MC_CTR`; etiquetas Mailchimp `Afinidad: …` y `Segmento: …`.

Secretos expuestos y su plan: ver `plan-rotacion-credenciales.md`.
