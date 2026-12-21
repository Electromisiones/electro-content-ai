# Plan de migración y rotación de credenciales expuestas

Estado: **plan, no ejecutado**. Requiere aprobación explícita antes de cada fase.
Relevado: 2026-12-19, con la API pública de n8n (34 workflows).

## 1. Qué está expuesto

Los valores no se copian acá. Se identifican por tipo y ubicación.

| # | Secreto | Dónde está escrito | Workflows activos afectados | Workflows inactivos afectados | Alcance si se filtra |
|---|---|---|---|---|---|
| S1 | API key de Mailchimp (datacenter us17) | Nodo `Config` (JSON) | Afinidad - Sincronización nocturna PrestaShop → Bitrix (v2) · Afinidad - Mailchimp ↔ Bitrix | — | Control total de la cuenta y de ~14.000 contactos |
| S2 | API key del WebService de PrestaShop | Nodo `Config` | Afinidad v2 | — | Lectura de catálogo, clientes y pedidos (según permisos de la key) |
| S3 | Webhook entrante Bitrix `rest/1/4axg…` | Nodo `Config` | Afinidad v2 · Afinidad MC ↔ Bitrix | — | Lectura y escritura de contactos |
| S4 | Webhook entrante Bitrix `rest/1/ndhv…` | URL de nodos HTTP | Cierre validaciones Mobbex · Validacion de Pedidos · Entregado Bitrix | TEST Mobbex (borrar) | Lectura y escritura de negociaciones |
| S5 | Webhook entrante Bitrix `rest/1/jwcc…` | URL de nodos HTTP | Bitrix → Google Sheet · Ventas chat | — | Según permisos del webhook |
| S6 | Token JWT del proveedor de chat (Botmaker) | Cabecera de nodo HTTP | Chat Electro Conectado | Chat Electro Bitrix | Envío de mensajes como la empresa |
| S7 | API key de n8n usada en esta auditoría | Pegada en el chat del proyecto | — | — | Control total de la instancia n8n hasta 2027-03 |
| S8 | Contraseña de `neondb_owner` (base «Asesor Electro») | Captura compartida en el chat del proyecto el 2026-12-21 | Todos los que usen una credencial Postgres con ese usuario y host (al menos «Postgres account 3») | — | Control total de la base, incluido `public` |

Además, 15 disparadores webhook/chat no tienen autenticación. Los activos y con efecto real: `afinidad-sync`, `afinidad-mailchimp`, `validacion-pedidos`, `bitrix-entregado`, el de *Ventas chat*, `botmaker-in`.

## 2. Dependencias

```
Bitrix (robots) ──► webhooks n8n validacion-pedidos / bitrix-entregado ──► S4 ──► Bitrix (negociaciones)
Cron 03:15 ──► Afinidad v2 ──► S2 PrestaShop, S3 Bitrix, S1 Mailchimp (etiquetas)
Cron 03:45 ──► Afinidad MC↔Bitrix ──► S1 Mailchimp, S3 Bitrix
Cron diario ──► Ventas chat ──► S5 Bitrix ──► Google Sheets
Botmaker ──► webhook botmaker-in ──► Chat Electro Conectado ──► S6 Botmaker
```

- Afinidad v2 debe terminar antes que Afinidad MC ↔ Bitrix (03:15 y 03:45). La segunda lee campos que la primera escribe.
- Ambos workflows de afinidad guardan en *static data* el mapa email → contacto. **Duplicar un workflow no copia ese estado**: la copia empieza de cero y vuelve a buscar hasta 5.000 emails por corrida en Bitrix. Por eso la migración se hace **editando en el lugar** (con respaldo exportado), no reemplazando por una copia.
- Los robots de Bitrix llaman a las URLs de `validacion-pedidos` y `bitrix-entregado`. Si se les agrega autenticación hay que actualizar los robots en el mismo momento.

## 3. Procedimiento por fases

Cada fase: exportar JSON del workflow (respaldo en `n8n/backups/`, sin secretos en el repo: el respaldo queda en Drive privado o en n8n como versión), cambiar, probar, observar una corrida real.

### Fase A · Credenciales protegidas sin cambiar secretos (riesgo bajo)

| Paso | Acción | Prueba | Recuperación |
|---|---|---|---|
| A1 | Crear credenciales en n8n: `Mailchimp (afinidad)` Basic Auth; reutilizar `PrestaShop WebService (lectura)`; `Bitrix webhook contactos` y `Bitrix webhook negociaciones` como *Header Auth* no aplica (Bitrix usa la URL): se guardan como credencial *Custom Auth* que inyecta la base URL, o como **variables de n8n** si el plan lo permite | — | Borrar credenciales |
| A2 | Afinidad v2: reemplazar `ps_key` por la credencial PrestaShop en los 6 nodos `PS ·` | Corrida manual con `modo_prueba: true`, comparar `Resumen` contra la última corrida nocturna (mismo número de clientes y métricas) | Restaurar la versión anterior desde el historial de versiones de n8n |
| A3 | Afinidad v2 y MC ↔ Bitrix: el nodo `Auth` deja de leer `mc_key`; los nodos `MC ·` usan la credencial Basic Auth | Corrida con `modo_prueba: true`; verificar `miembros_mailchimp` ≈ 14.000 | Igual que A2 |
| A4 | Workflows Mobbex/Entregado/Ventas chat: base URL de Bitrix desde credencial o variable | Ejecución con un deal de prueba en etapa de validación | Versión anterior |
| A5 | Chat Electro Conectado: token a credencial *Header Auth* | Mensaje de prueba por el canal de Botmaker | Versión anterior |

Ventana sugerida: martes a jueves, 10:00–12:00, lejos de la corrida 03:15–04:00 y con alguien mirando Bitrix.

### Fase B · Rotación (riesgo medio, corta cada secreto viejo)

Orden: primero lo que menos se usa, al final lo que usan los robots de Bitrix.

1. **S7 n8n API key**: revocarla y crear una nueva solo cuando se necesite.
2. **S2 PrestaShop**: crear key nueva con permisos GET únicamente sobre los recursos usados (orders, order_details, products, carts, customers, addresses); actualizar la credencial; borrar la vieja.
3. **S1 Mailchimp**: crear key `Afinidad`, actualizar credencial, correr afinidad manual, borrar la key vieja. ECAI ya usa su propia key (`Mailchimp ECAI (lectura)`).
4. **S6 Botmaker**: regenerar token en Botmaker, actualizar credencial.
5. **S3/S4/S5 Bitrix**: crear webhooks entrantes nuevos con permisos mínimos (CRM solamente), actualizar credenciales, verificar cada workflow, luego eliminar los webhooks viejos en Bitrix.

Prueba de cada rotación: una corrida exitosa del workflow afectado y la confirmación de que el secreto viejo devuelve 401.
Recuperación: mientras no se borre el secreto viejo, volver la credencial al valor anterior. Por eso **el secreto viejo se elimina recién después de una corrida nocturna exitosa**.

### Fase C · Webhooks sin autenticación

- `afinidad-sync`, `afinidad-mailchimp`: *Header Auth*; si nadie los usa, eliminarlos (existen para disparo manual desde Claude).
- `validacion-pedidos`, `bitrix-entregado`: Bitrix no manda cabeceras propias. Agregar un parámetro `token` en la URL del robot y validarlo en el primer nodo; actualizar ambos robots en el mismo momento.
- `botmaker-in`: validar la firma o token que manda Botmaker.
- Desactivar *SarcasticBot* (activo, webhook abierto, sin uso).

### Fase D · Limpieza del historial

Los secretos viejos siguen visibles en versiones anteriores de los workflows y en datos de ejecuciones. Después de rotar, no hace falta borrarlos (ya no sirven), pero conviene reducir la retención de ejecuciones con datos.

## 4. Riesgos y mitigación

| Riesgo | Mitigación |
|---|---|
| Afinidad pierde su mapa de static data | Editar en el lugar, nunca duplicar y reemplazar |
| Robots de Bitrix fallan al cambiar URLs | Cambiar robot y workflow juntos; probar con un deal de prueba |
| Una corrida nocturna falla sin que nadie lo vea | Asignar `ErrorHandler` como error workflow a los de afinidad (hoy no lo tienen) |
| Se borra un secreto viejo antes de tiempo | Borrar solo tras una corrida exitosa con el nuevo |

## 5. Esfuerzo estimado

Fase A: 2–3 horas. Fase B: 1–2 horas más el acceso a Mailchimp, PrestaShop, Bitrix y Botmaker. Fase C: 1 hora. Total: medio día con Gustavo disponible para las consolas.

## S8 · Rotación de `neondb_owner` (agregado 2026-12-21)

1. Listar las credenciales de n8n con host `ep-muddy-night-…` y usuario `neondb_owner`, y los workflows que las usan (con el historial de ejecuciones).
2. Pasar los workflows de ECAI a «Postgres ECAI» (`ecai_app`) y probarlos. Solo el workflow de migraciones sigue con el usuario dueño.
3. Fuera del horario comercial: Gustavo restablece la contraseña en Neon (Roles → neondb_owner → Reset password) y la pega de inmediato en cada credencial del paso 1.
4. Correr una ejecución de prueba de cada workflow afectado. Reversión: si algo falla, la credencial se corrige con la nueva contraseña (la vieja ya no sirve, por eso el paso 1 tiene que estar completo antes).
