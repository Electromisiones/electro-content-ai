# Requisitos de seguridad previos a la Etapa 2

| # | Requisito | Estado | Quién | Cómo |
|---|---|---|---|---|
| R1 | Credencial OpenAI propia («OpenAI ECAI») con límite de gasto | Pendiente | Gustavo crea la key en un proyecto de OpenAI con límite mensual; la carga en n8n. Claude cambia WF00 a esa credencial | Igual que se hizo con Mailchimp |
| R2 | Rol de base con permisos mínimos (`ecai_app`) | Pendiente | Claude crea el rol con acceso solo al schema `ecai`; Gustavo define la contraseña en Neon y crea la credencial «Postgres ECAI» | Ningún secreto pasa por el chat |
| R3 | Destino de alertas de error | Pendiente | Gustavo indica el email | `ecai.config.notificaciones.email_destino` |
| R4 | Rotación de secretos expuestos S1–S6 | Pendiente | Coordinado, de a uno, después de las 22 h | Ver `../plan-rotacion-credenciales.md`: editar en el lugar con respaldo, probar y observar una corrida real antes del siguiente |
| R5 | Revocar la API key de n8n (S7) | Pendiente | Gustavo, al terminar las tareas que la necesitan | Configuración de n8n → API |

El orden propuesto empieza por R1 a R3 (no tocan integraciones existentes), sigue con la Fase A del plan de rotación (pasar secretos a credenciales sin cambiar su valor) y deja para el final las rotaciones que requieren cambiar valores en Mailchimp, Bitrix, PrestaShop y Botmaker.
