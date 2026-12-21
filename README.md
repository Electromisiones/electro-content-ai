# Electro Content AI

Sistema de inteligencia de marketing de Electro Misiones: investiga, propone, ejecuta bajo supervisión humana, mide y aprende. Corre en n8n (n8n Cloud), usa OpenAI como motor de IA y guarda todo su estado en el schema `ecai` de Neon PostgreSQL.

## Estado

| Etapa | Estado |
|---|---|
| 0 · Auditoría técnica | Completa (ver `docs/inventario-n8n.md`) |
| 1 · Infraestructura (WF00, WF01, WF02 inicial) | Completa (ver `docs/pruebas/etapa-1.md` y `docs/informe-calidad-mailchimp.md`) |
| 2 · Aprendizajes históricos | Aprobada con condiciones (ver `docs/etapa-2/`) |
| 3–9 | Pendientes de aprobación |

Funcionalidades documentadas para etapas futuras (sin implementar): `docs/roadmap.md`.

## Estructura

```
sql/migrations/   Migraciones del schema ecai (idempotentes, en orden)
sql/tests/        Pruebas de funciones SQL (corren en una transacción que se revierte)
n8n/workflows/    Exportaciones JSON de los workflows ECAI (sin secretos)
docs/             Inventario, decisiones técnicas, permisos, plan de rotación, pruebas e informe de calidad de datos
scripts/          Utilidades (exportar workflows desde la API de n8n, probar el SQL en un PostgreSQL local)
```

## Workflows ECAI en n8n

| Workflow | ID | Rol | Estado |
|---|---|---|---|
| ECAI · WF00 · OpenAI | jvtqwd8FDcZbW7R4 | Única puerta a OpenAI: prompt versionado, modelo por rol, presupuesto, registro de tokens y costo | Desactivado |
| ECAI · WF00 · Errores | CMl1kUuUPqN0BQXU | Error workflow: registra en `ecai.errores` y avisa por email | Desactivado |
| ECAI · tool · Mailchimp GET (lectura) | ZDWzWK32L2kdAKY1 | Herramienta de solo lectura con lista blanca de rutas | Desactivado |
| ECAI · WF01 · Auditoría Mailchimp (lectura) | vU7yj9cbxxJ4cDWi | Audiencias, grupos, segmentos, etiquetas, campos, tienda y su sincronización con PrestaShop, campañas y métricas → `ecai` | Desactivado |
| ECAI · TEST · WF00 | 2nEqMDjym3wQXae6 | Prueba de extremo a extremo de WF00 + pruebas SQL (13) | Desactivado |
| ECAI · TEST · WF01 validación (lectura) | OHrYjyknsnDRiqZp | Relee tres campañas reales de Mailchimp y las compara con `ecai` | Desactivado |
| ECAI · util · Migraciones SQL | pewyXfufFLYuf7f1 | Aplica migraciones en Neon | Desactivado |
| ECAI · util · Inspección Neon (solo lectura) | kJLcdSsB8QsjAOWW | Consultas de verificación | Desactivado |

Todos quedan desactivados. En n8n 2.x una ejecución por API/MCP requiere publicar el workflow: para cada prueba se publica, se ejecuta y se despublica de inmediato (ver `docs/decisiones/ADR-003-n8n-publicacion.md`).

## Reglas

- Ningún secreto en el repositorio. Las credenciales viven solo en n8n.
- `ecai.config.modo_prueba = true` hasta que se apruebe lo contrario.
- Ningún agente envía campañas, modifica contactos ni ejecuta SQL arbitrario.
- Durante la Etapa 2 no se consulta PrestaShop. Las ejecuciones intensivas van de 22:00 a 06:00 (Buenos Aires).
- Cambios en workflows existentes (afinidad, Mobbex, etc.) solo con autorización explícita.
