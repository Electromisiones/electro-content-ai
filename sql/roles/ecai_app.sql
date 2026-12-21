-- Rol de aplicación de Electro Content AI con permisos mínimos.
-- Lo ejecuta una persona en el SQL Editor de Neon (base neondb), reemplazando la contraseña.
-- La contraseña no se guarda en el repositorio ni se comparte en el chat: va directo a la credencial de n8n.
-- Puede usar solo el schema ecai a través del grupo ecai_rw (leer, insertar y actualizar; no borrar ni crear tablas).
-- No tiene permisos sobre public (productos, historiales de chat) ni sobre neon_auth.

CREATE ROLE ecai_app LOGIN PASSWORD 'REEMPLAZAR_POR_UNA_CONTRASEÑA_LARGA_Y_ALEATORIA' CONNECTION LIMIT 10;
GRANT CONNECT ON DATABASE neondb TO ecai_app;
GRANT ecai_rw TO ecai_app;
ALTER ROLE ecai_app SET search_path = ecai;
ALTER ROLE ecai_app SET statement_timeout = '60s';
ALTER ROLE ecai_app SET idle_in_transaction_session_timeout = '60s';

-- Verificación (debe devolver: t, t, f, f, f)
SELECT has_table_privilege('ecai_app', 'ecai.mc_campanas', 'SELECT')  AS lee_ecai,
       has_table_privilege('ecai_app', 'ecai.memoria', 'INSERT')      AS escribe_ecai,
       has_table_privilege('ecai_app', 'ecai.memoria', 'DELETE')      AS borra_ecai,
       has_table_privilege('ecai_app', 'public.productos', 'SELECT')  AS lee_public,
       has_schema_privilege('ecai_app', 'ecai', 'CREATE')             AS crea_en_ecai;
