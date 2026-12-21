# Etapa 1 · Pruebas realizadas

Todas las pruebas corrieron el 2026-12-21 (salvo indicación) contra la instancia real de n8n y la base Neon. Mailchimp se usó **solo con GET** a través de `ECAI · tool · Mailchimp GET (lectura)`. Los workflows se publicaron únicamente durante cada ejecución y quedaron desactivados.

## Resumen

| # | Prueba | Ejecución n8n | Resultado |
|---|---|---|---|
| 1 | Migraciones 001–003 en Neon | 2026-12-19 | OK: 18 tablas, 10 funciones |
| 2 | Migración 004 (métricas por día, sincronización de tienda) | 16898 | OK: `schema_migrations` = 001,002,003,004; PK `mc_metricas (campana_id, dia)` |
| 3 | Pruebas SQL locales (PostgreSQL 16, `scripts/probar_sql_local.sh`) | local | 13/13 PASS; migraciones aplicadas dos veces sin error |
| 4 | Pruebas SQL en Neon dentro de una transacción revertida | 16913 | 13/13 PASS, 0 residuos |
| 5 | WF00 de extremo a extremo (prompt versionado → OpenAI → consumo) | 16913 / 16914 | OK: gpt-6-luna, JSON válido, 43/41 tokens, US$ 0,000025 |
| 6 | Error workflow (registro en `ecai.errores`) | 2026-12-19, 16818 | OK |
| 7 | Conexión Mailchimp con la credencial «Mailchimp ECAI (lectura)» | 16900 | OK: 22 llamadas GET sin error |
| 8 | Auditoría histórica completa (WF01, corrida 1) | 16900 | OK: 1 audiencia, 114 elementos de estructura, 1 tienda, 335 campañas, 200 métricas |
| 9 | Auditoría (WF01, corrida 2) + lectura de pedidos recientes | 16904 | OK: mismos conteos |
| 10 | Duplicados tras dos corridas | 16903 / 16908 | 0 campañas duplicadas, 0 métricas duplicadas (campaña, día) |
| 11 | Validación contra tres campañas reales | 16911 | 45/45 campos idénticos |

## Idempotencia (prueba 10)

Conteos en `ecai` antes y después de la segunda corrida:

| Tabla | Tras corrida 1 | Tras corrida 2 |
|---|---|---|
| mc_audiencias | 1 | 1 |
| mc_estructura | 114 | 114 |
| mc_tiendas | 1 | 1 |
| mc_campanas | 335 | 335 |
| mc_metricas | 200 | 200 |
| mc_auditorias | 1 | 2 (una fila por corrida, por diseño: es el historial) |

Las métricas se guardan una vez por campaña y por día (hora de Buenos Aires). Una segunda corrida el mismo día actualiza la fila; una corrida en otro día agrega una foto nueva, que es la serie histórica que usará WF07.

## Validación contra campañas reales (prueba 11)

`ECAI · TEST · WF01 validación (lectura)` vuelve a pedir a Mailchimp `/reports/{id}` y compara 15 campos con lo guardado en `ecai`: asunto, fecha de envío, audiencia, enviados, rebotes duros y blandos, aperturas únicas, tasa de apertura, clics únicos, tasa de clic, bajas, quejas, pedidos, ingresos y moneda.

| Campaña | Asunto | Diferencias |
|---|---|---|
| 0c6138ce43 | 🎁 Regalos para la casa con hasta 22% OFF (18/12, toda la audiencia) | 0 de 15 |
| 2f52c2de85 | Esta Navidad date el gusto 🎄 (15/12, reenvío segmentado) | 0 de 15 |
| 7fe28b39f7 | Que el calor se quede afuera: hasta 15% OFF ☀️ (25/11, con 4 pedidos) | 0 de 15 |

## Problemas encontrados durante las pruebas y su corrección

1. **Pedidos en orden cronológico ascendente.** La primera corrida leyó los 1000 pedidos más antiguos (2022–2024) y concluyó por error que la sincronización estaba detenida. Se agregó una fase C que lee también los 1000 más recientes. La segunda corrida mostró el último pedido del mismo día.
2. **Parámetros separados por coma.** En el nodo Postgres, un `queryReplacement` de texto con comas se divide en varios parámetros. La consulta de validación usa ahora un arreglo literal. Regla: pasar listas siempre como expresión de arreglo.
3. **`availableInMCP` se apaga al despublicar.** Cada vez que un workflow se despublica, n8n vuelve a dejar el acceso MCP en falso. El procedimiento de prueba ahora lo reactiva antes de publicar (ADR-011).

## Cómo repetir las pruebas

- SQL local: `scripts/probar_sql_local.sh` (requiere PostgreSQL 16 instalado).
- En n8n: publicar el workflow de prueba, ejecutarlo por MCP y despublicarlo (ADR-003). Los disparadores de prueba usan el cron `0 0 1 1 *`.
