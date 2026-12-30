-- 025 · Endurecimiento de la interfaz antes de las pruebas de seguridad (pedido de Gustavo, 2026-12-30)
-- 1. Usuarios de prueba: no pueden aprobar ni modificar contenidos o parámetros reales.
-- 2. Pedidos simultáneos: se serializan por usuario, por IP y por contenido; una versión admite una sola decisión por rol.
-- 3. Interpretaciones simultáneas: una en curso por usuario y tres en todo el sistema (evita superar el presupuesto en ráfaga).
-- 4. Desactivar un usuario o cambiar su contraseña cierra todas sus sesiones.

-- 1 y 2 · Decisiones sobre contenidos ---------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION ecai.contenido_decidir(p_contenido bigint, p_version integer, p_hash text, p_persona text, p_rol text,
                                                  p_decision text, p_comentario text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql AS $$
DECLARE h text; pv text; ultima int; c ecai.contenidos%ROWTYPE; v_prueba boolean;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('contenido:' || p_contenido));
  SELECT * INTO c FROM ecai.contenidos WHERE id = p_contenido FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'contenido % inexistente', p_contenido USING ERRCODE = 'check_violation'; END IF;
  IF p_decision NOT IN ('aprobado','rechazado','cambios') THEN RAISE EXCEPTION 'decisión inválida: %', p_decision USING ERRCODE = 'check_violation'; END IF;
  v_prueba := EXISTS (SELECT 1 FROM ecai.ui_usuarios uu WHERE uu.persona = p_persona AND uu.es_prueba);
  IF v_prueba AND c.lote IS DISTINCT FROM 'prueba_seguridad' THEN
    RAISE EXCEPTION 'los usuarios de prueba no pueden decidir sobre contenidos reales' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF c.lote = 'prueba_seguridad' AND NOT v_prueba THEN
    RAISE EXCEPTION 'este contenido es solo para pruebas de seguridad' USING ERRCODE = 'check_violation';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM ecai.aprobadores WHERE persona = p_persona AND rol = p_rol AND activo AND 'contenido' = ANY (alcance)) THEN
    RAISE EXCEPTION 'persona sin permiso: % como %', p_persona, p_rol USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT hash, parametros_version INTO h, pv FROM ecai.contenido_versiones WHERE contenido_id = p_contenido AND version = p_version;
  IF h IS NULL OR h <> p_hash THEN RAISE EXCEPTION 'la huella no coincide con la versión %', p_version USING ERRCODE = 'check_violation'; END IF;
  ultima := (SELECT max(version) FROM ecai.contenido_versiones WHERE contenido_id = p_contenido);
  IF p_version <> ultima THEN RAISE EXCEPTION 'solo se decide sobre la última versión (%)', ultima USING ERRCODE = 'check_violation'; END IF;
  IF EXISTS (SELECT 1 FROM ecai.aprobaciones WHERE objeto_tipo = 'contenido' AND objeto_id = p_contenido::text AND version = p_version
               AND rol = p_rol AND invalidada_en IS NULL) THEN
    RAISE EXCEPTION 'esta versión ya tiene una decisión de %; se necesita una versión nueva', p_rol USING ERRCODE = 'check_violation';
  END IF;
  IF p_rol = 'aprobador' AND p_decision = 'aprobado' THEN
    IF c.derivacion IS NOT NULL AND NOT COALESCE((c.derivacion->>'resuelta')::boolean, false) THEN
      RAISE EXCEPTION 'tiene observaciones derivadas a revisión humana sin resolver' USING ERRCODE = 'check_violation';
    END IF;
    IF pv ILIKE '%propuesto%' THEN
      RAISE EXCEPTION 'se generó con parámetros propuestos sin aprobar; solo sirve como prueba' USING ERRCODE = 'check_violation';
    END IF;
    IF c.requiere_revision_tecnica AND NOT EXISTS (
         SELECT 1 FROM ecai.aprobaciones WHERE objeto_tipo = 'contenido' AND objeto_id = p_contenido::text AND hash_contenido = p_hash
           AND rol = 'revisor_tecnico' AND decision = 'aprobado' AND invalidada_en IS NULL) THEN
      RAISE EXCEPTION 'requiere revisión técnica humana aprobada de esta versión' USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  INSERT INTO ecai.aprobaciones (objeto_tipo, objeto_id, hash_contenido, decision, comentario, decidido_por, version, rol)
  VALUES ('contenido', p_contenido::text, p_hash, p_decision, p_comentario, p_persona, p_version, p_rol);
  UPDATE ecai.contenidos SET
      derivacion = CASE WHEN p_rol = 'revisor_tecnico' AND p_decision = 'aprobado' AND derivacion IS NOT NULL
                        THEN derivacion || jsonb_build_object('resuelta', true, 'resuelta_por', p_persona, 'resuelta_en', now()) ELSE derivacion END,
      estado = CASE
      WHEN p_decision = 'cambios' THEN 'cambios_pedidos'
      WHEN p_decision = 'rechazado' THEN 'rechazado'
      WHEN p_rol = 'aprobador' THEN 'aprobado'
      ELSE 'pendiente_aprobacion' END
   WHERE id = p_contenido;
  RETURN jsonb_build_object('ok', true, 'estado', (SELECT estado FROM ecai.contenidos WHERE id = p_contenido));
END $$;

-- 4 · Desactivar o cambiar contraseña cierra sesiones ------------------------------------------------------------------
CREATE OR REPLACE FUNCTION ecai.ui_usuarios_cerrar_sesiones() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
BEGIN
  IF (OLD.activo AND NOT NEW.activo) OR NEW.rol IS DISTINCT FROM OLD.rol THEN
    UPDATE ecai.ui_sesiones SET cerrada_en = now() WHERE usuario = NEW.usuario AND cerrada_en IS NULL;
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS ui_usuarios_cerrar_sesiones ON ecai.ui_usuarios;
CREATE TRIGGER ui_usuarios_cerrar_sesiones AFTER UPDATE OF activo, rol ON ecai.ui_usuarios
  FOR EACH ROW EXECUTE FUNCTION ecai.ui_usuarios_cerrar_sesiones();

-- Baja de usuario (solo dueño): desactiva, cierra sesiones y anula el código de activación.
CREATE OR REPLACE FUNCTION ecai.ui_usuario_baja(p_usuario text) RETURNS jsonb LANGUAGE plpgsql AS $$
BEGIN
  UPDATE ecai.ui_usuarios SET activo = false, activacion_hash = NULL, activacion_vence = NULL WHERE usuario = p_usuario;
  UPDATE ecai.ui_sesiones SET cerrada_en = now() WHERE usuario = p_usuario AND cerrada_en IS NULL;
  RETURN jsonb_build_object('usuario', p_usuario, 'activo', false,
    'sesiones_abiertas', (SELECT count(*) FROM ecai.ui_sesiones WHERE usuario = p_usuario AND cerrada_en IS NULL));
END $$;
REVOKE ALL ON FUNCTION ecai.ui_usuario_baja(text) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ecai_rw') THEN EXECUTE 'REVOKE ALL ON FUNCTION ecai.ui_usuario_baja(text) FROM ecai_rw'; END IF;
END $$;

-- 5 · Bloqueo por red y no solo por dirección exacta: quien rota direcciones dentro de la misma red (/24 en IPv4, /48 en IPv6)
--     suma sus fallos. Hallado en las pruebas: el atacante simulado usó 16 direcciones de la misma red.
CREATE OR REPLACE FUNCTION ecai.ui_red(p_ip text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN p_ip ~ '^\d+\.\d+\.\d+\.\d+$' THEN regexp_replace(p_ip, '\.\d+$', '.0/24')
              WHEN p_ip LIKE '%:%' THEN array_to_string((string_to_array(p_ip, ':'))[1:3], ':') || '::/48'
              ELSE COALESCE(p_ip, '') END;
$$;
CREATE OR REPLACE FUNCTION ecai.ui_ip_bloqueada(p_ip text) RETURNS boolean LANGUAGE sql STABLE AS $$
  SELECT count(*) >= (ecai.ui_config()->>'max_fallos_ip_15min')::int FROM ecai.ui_eventos
   WHERE ecai.ui_red(ip) = ecai.ui_red(p_ip) AND NOT ok AND accion IN ('login','activar') AND en > now() - interval '15 minutes';
$$;

-- 2 · Login y activación serializados por IP y por usuario -------------------------------------------------------------
-- Se envuelven las funciones de 024: el candado transaccional evita que una ráfaga simultánea esquive los contadores.
DO $$ BEGIN
  -- Solo la primera vez: si ya existen las bases, la migración 024 reaplicada no cambia su lógica.
  IF to_regprocedure('ecai.ui_login_base(text,text,text,text)') IS NULL THEN
    ALTER FUNCTION ecai.ui_login(text, text, text, text) RENAME TO ui_login_base;
  END IF;
  IF to_regprocedure('ecai.ui_activar_base(text,text,text,text,text)') IS NULL THEN
    ALTER FUNCTION ecai.ui_activar(text, text, text, text, text) RENAME TO ui_activar_base;
  END IF;
END $$;
REVOKE ALL ON FUNCTION ecai.ui_login_base(text, text, text, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION ecai.ui_activar_base(text, text, text, text, text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION ecai.ui_login(p_usuario text, p_password text, p_ip text, p_origen text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('ip:' || ecai.ui_red(p_ip)));
  PERFORM pg_advisory_xact_lock(hashtext('usuario:' || lower(COALESCE(p_usuario, ''))));
  RETURN ecai.ui_login_base(p_usuario, p_password, p_ip, p_origen);
END $$;
CREATE OR REPLACE FUNCTION ecai.ui_activar(p_usuario text, p_codigo text, p_password text, p_ip text, p_origen text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('ip:' || ecai.ui_red(p_ip)));
  PERFORM pg_advisory_xact_lock(hashtext('usuario:' || lower(COALESCE(p_usuario, ''))));
  RETURN ecai.ui_activar_base(p_usuario, p_codigo, p_password, p_ip, p_origen);
END $$;

-- 1, 2 y 3 · Despachador: candado por usuario, límites de usuarios de prueba e interpretaciones en curso ---------------
DO $$ BEGIN
  IF to_regprocedure('ecai.api_base(text,text,text,jsonb,text,text)') IS NULL THEN
    ALTER FUNCTION ecai.api(text, text, text, jsonb, text, text) RENAME TO api_base;
  END IF;
END $$;
REVOKE ALL ON FUNCTION ecai.api_base(text, text, text, jsonb, text, text) FROM PUBLIC;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ecai_rw') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION ecai.api_base(text, text, text, jsonb, text, text) FROM ecai_rw';
    EXECUTE 'REVOKE ALL ON FUNCTION ecai.ui_login_base(text, text, text, text) FROM ecai_rw';
    EXECUTE 'REVOKE ALL ON FUNCTION ecai.ui_activar_base(text, text, text, text, text) FROM ecai_rw';
  END IF;
END $$;

CREATE OR REPLACE FUNCTION ecai.api(p_token text, p_csrf text, p_accion text, p_datos jsonb, p_ip text, p_origen text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ecai, pg_temp AS $$
DECLARE s ecai.ui_sesiones%ROWTYPE; u ecai.ui_usuarios%ROWTYPE; acc text := left(COALESCE(p_accion, ''), 60); d jsonb := COALESCE(p_datos, '{}');
  motivo text; lote text;
BEGIN
  SELECT * INTO s FROM ecai.ui_sesiones WHERE token_hash = ecai.ui_hash(p_token) AND cerrada_en IS NULL;
  IF FOUND THEN
    PERFORM pg_advisory_xact_lock(hashtext('ui:' || s.usuario));
    SELECT * INTO u FROM ecai.ui_usuarios WHERE usuario = s.usuario AND activo;
  END IF;
  -- Reglas extra solo si la sesión es válida (si no, api_base responde y registra el rechazo).
  IF u.usuario IS NOT NULL AND p_origen IS NOT DISTINCT FROM ecai.ui_config()->>'origen_permitido' AND s.csrf_hash = ecai.ui_hash(p_csrf) THEN
    IF u.es_prueba THEN
      IF acc IN ('parametro_proponer','parametro_aprobar','parametro_rechazar','parametro_revertir','instruccion_aplicar') THEN
        motivo := 'los usuarios de prueba no pueden modificar parámetros reales';
      ELSIF acc = 'contenido_decidir' THEN
        SELECT c.lote INTO lote FROM ecai.contenidos c WHERE c.id = NULLIF(d->>'contenido_id', '')::bigint;
        IF lote IS DISTINCT FROM 'prueba_seguridad' THEN motivo := 'los usuarios de prueba no pueden decidir sobre contenidos reales'; END IF;
      END IF;
    END IF;
    IF motivo IS NULL AND acc = 'instruccion_preparar' THEN
      IF EXISTS (SELECT 1 FROM ecai.ui_instrucciones WHERE usuario = u.usuario AND estado = 'pendiente' AND creado_en > now() - interval '5 minutes') THEN
        motivo := 'Ya hay una instrucción interpretándose. Esperá a que termine.';
      ELSIF (SELECT count(*) FROM ecai.ui_instrucciones WHERE estado = 'pendiente' AND creado_en > now() - interval '5 minutes') >= 3 THEN
        motivo := 'Hay varias instrucciones interpretándose. Probá en unos minutos.';
      END IF;
    END IF;
    IF motivo IS NOT NULL THEN
      PERFORM ecai.ui_evento(u.usuario, acc, false, CASE WHEN u.es_prueba AND acc <> 'instruccion_preparar' THEN 'permiso' ELSE 'regla' END,
                             jsonb_build_object('mensaje', motivo, 'prueba', u.es_prueba), p_ip, p_origen);
      RETURN jsonb_build_object('ok', false, 'codigo', CASE WHEN acc = 'instruccion_preparar' THEN 'regla' ELSE 'permiso' END, 'error', motivo);
    END IF;
  END IF;
  BEGIN
    RETURN ecai.api_base(p_token, p_csrf, p_accion, p_datos, p_ip, p_origen);
  EXCEPTION WHEN OTHERS THEN
    -- Red de seguridad: un error inesperado nunca corta la respuesta ni expone detalles.
    PERFORM ecai.ui_evento(u.usuario, acc, false, 'error', jsonb_build_object('sqlstate', SQLSTATE), p_ip, p_origen);
    RETURN jsonb_build_object('ok', false, 'codigo', 'error', 'error', 'No se pudo completar la acción (código ' || SQLSTATE || ')');
  END;
END $$;

DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ecai_rw') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION ecai.api(text, text, text, jsonb, text, text) TO ecai_rw';
    EXECUTE 'GRANT EXECUTE ON FUNCTION ecai.ui_login(text, text, text, text) TO ecai_rw';
    EXECUTE 'GRANT EXECUTE ON FUNCTION ecai.ui_activar(text, text, text, text, text) TO ecai_rw';
  END IF;
END $$;
