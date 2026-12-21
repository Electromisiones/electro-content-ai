# Decisiones técnicas

## ADR-001 · Lógica determinista en SQL, orquestación en n8n

Registro de ejecuciones, idempotencia, cálculo de costos, límites de presupuesto, versionado de prompts y guardado de Mailchimp son funciones del schema `ecai` (`sql/migrations/002`). Los workflows de n8n solo las llaman.
Motivo: se prueban sin n8n (`sql/tests/`), corren en una transacción, y un agente nunca necesita SQL libre: solo funciones con parámetros.

## ADR-002 · Una sola puerta a OpenAI

Toda llamada a OpenAI pasa por `ECAI · WF00 · OpenAI`. Recibe `prompt_clave` (y opcionalmente versión), toma el modelo del rol del prompt en `ecai.modelos`, verifica el presupuesto antes de llamar y registra tokens y costo después.
Consecuencia: cambiar de modelo es un `UPDATE ecai.modelos`; cambiar un prompt es `ecai.prompt_publicar(...)`, que crea una versión nueva y retira la anterior. Los agentes ReAct (Etapa 4) usarán nodos *AI Agent*; su consumo se registrará con la misma función `ecai.registrar_consumo`.

## ADR-003 · Publicación en n8n 2.x

En n8n 2.x guardar un workflow crea un borrador; MCP y los disparadores usan la versión publicada. Los sub-workflows (`Execute Workflow`) y el error workflow **sí funcionan sin publicar** (verificado).
Para probar un workflow con disparador programado se publica, se ejecuta por MCP y se despublica en el mismo minuto. Los disparadores de prueba usan el cron `0 0 1 1 *` (1 de enero) para que una publicación olvidada no dispare nada en el corto plazo.

## ADR-004 · Llaves dobles en consultas SQL desde n8n

El nodo Postgres de n8n resuelve llaves dobles dentro del texto de la consulta aunque no empiece con `=`. Las plantillas de prompts usan `{{variable}}`, así que:
- nunca se escriben prompts literales en una consulta ejecutada desde n8n: se pasan como parámetro (`$1`) o se construyen con `repeat(chr(123), 2)`;
- `ecai.prompt_publicar` se llama siempre con parámetros.

## ADR-005 · Modelos sin temperatura

La familia gpt-6 rechaza `temperature` distinta de 1. `ecai.modelos.temperatura` queda en NULL y WF00 solo la envía si tiene valor.

## ADR-006 · Mailchimp en solo lectura por construcción

Mailchimp no ofrece keys de solo lectura. La garantía está en `ECAI · tool · Mailchimp GET (lectura)`: solo método GET, lista blanca de rutas (`/lists`, `/campaigns`, `/reports`, `/ecommerce/stores`) y exclusión de `/members`, `/actions` y `/batches`. WF01 no lee miembros: no transfiere datos personales.

## ADR-007 · Credenciales propias de ECAI

ECAI no reutiliza secretos escritos en otros workflows. La key de Mailchimp de ECAI es propia y se puede revocar sin afectar la afinidad.

## ADR-008 · Modo de prueba global

`ecai.config.modo_prueba` arranca en `true`. Cada ejecución y cada consumo registran el modo con que corrieron. Las etapas de envío (WF06) deberán rechazar cualquier destinatario que no sea interno mientras sea `true`.

## ADR-009 · Métricas de campaña: una foto por día

`ecai.mc_metricas` tiene clave `(campana_id, dia)`, con `dia` en hora de Buenos Aires. Repetir WF01 el mismo día actualiza la foto; correrlo otro día agrega una nueva. Así las corridas repetidas no duplican y se conserva la evolución de cada campaña (aperturas y ventas tardías), que necesita WF07.

## ADR-010 · Sincronización PrestaShop sin datos personales

WF01 lee de `/ecommerce/stores/{id}` solo conteos (`fields=total_items`) de productos, clientes, carritos y reglas de promoción, y de los pedidos únicamente id, fechas, moneda, total, estado de pago y campaña asociada. Nunca nombres, emails ni direcciones. Como Mailchimp devuelve los pedidos del más antiguo al más nuevo, se leen los primeros 1000 y los últimos 1000. El resultado se guarda en `ecai.mc_tiendas.sincronizacion`.

## ADR-011 · Acceso MCP y publicación

Al despublicar un workflow, n8n 2.x vuelve a poner `availableInMCP` en falso. Para probar por MCP: activar `availableInMCP`, publicar, ejecutar, despublicar. Las exportaciones del repositorio quedan con `availableInMCP: false`.
