# Permisos en n8n y acceso mínimo

Verificado el 2026-12-19 con la API pública.

## Lo que ofrece la instancia

| Capacidad | Disponible | Evidencia |
|---|---|---|
| Versión | n8n 2.x (modelo borrador / publicación) | Los workflows exponen `activeVersionId` y `versionCounter`; MCP solo ejecuta la versión publicada |
| Proyectos de equipo | Sí | Existen *Vectorizacion*, *AVD*, *Testing* |
| Usuarios | 2: owner (Gustavo) y un admin | `GET /users` |
| Variables de n8n | Sí (0 definidas) | `GET /variables` responde 200 |
| SSO / LDAP / SAML | No | `/rest/settings` |
| API keys con scopes | No verificable; en n8n los scopes son de planes Enterprise. La key actual tiene acceso total | — |
| Listar credenciales por API | No (`GET /credentials` → 405) | — |

## Accesos que usa ECAI hoy

| Recurso | Credencial | Nivel | Debería ser |
|---|---|---|---|
| Neon | `Postgres account 3` (rol `neondb_owner`) | Dueño de la base | Rol de login miembro de `ecai_rw` (creado en la migración 001, sin login) |
| OpenAI | `OpenAi account` (compartida con otros workflows) | Proyecto OpenAI compartido | `OpenAI ECAI` con proyecto propio y tope de gasto en OpenAI |
| Mailchimp | `Mailchimp ECAI (lectura)` (key propia) | Mailchimp no tiene keys de solo lectura | Igual; la lectura se garantiza con la lista blanca de rutas de `ECAI · tool · Mailchimp GET` |
| SMTP | `ai@electro.com.ar` | Envío | Igual; solo para avisos internos de error |
| n8n API | Key del owner | Total | Revocar al terminar cada etapa |

## Recomendaciones (requieren autorización)

1. **Proyecto de equipo `Electro Content AI`** en n8n: mover los workflows ECAI y crear allí sus credenciales, para que no se mezclen con los de producción y se puedan compartir con un rol *Editor* sin dar acceso a Mobbex o afinidad.
2. **Rol de base `ecai_app`** (con login, desde la consola de Neon) miembro de `ecai_rw`, y **`ecai_agente`** miembro de `ecai_ro` para las herramientas de agentes de la Etapa 3. Con eso ECAI deja de usar `neondb_owner`.
3. **Proyecto OpenAI dedicado** con límite mensual de US$ 40 en la consola de OpenAI, como segunda barrera además del límite de `ecai.config`.
4. **Revocar la API key de n8n** pegada en el chat al cerrar la Etapa 1.
