#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
ENV_FILE="${ROOT_DIR}/.env"

[[ -f "${ENV_FILE}" ]] || { printf 'Falta %s\n' "${ENV_FILE}" >&2; exit 1; }

set -a
source "${ENV_FILE}"
set +a

: "${POSTGRES_DB:?POSTGRES_DB no definido}"

docker exec -i -u postgres postgres psql \
    -v ON_ERROR_STOP=1 \
    -d "${POSTGRES_DB}" <<'SQL'
SELECT pg_has_role('reporting_user1', 'pg_read_all_stats', 'MEMBER') AS reporting_puede_leer_estadisticas;

DO $do$
DECLARE
    v_n BIGINT;
BEGIN
    SET LOCAL ROLE reporting_user1;

    SELECT count(*) INTO v_n FROM consumos_pendientes;

    BEGIN
        INSERT INTO productos_recepcion (nombre, categoria, precio_unitario)
        VALUES ('PRUEBA_SEGURIDAD_SH', 'AGUA', 1);
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo INSERT';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        CREATE TABLE prueba_reporting_sh (id INT);
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo CREATE TABLE';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        UPDATE consumos_pendientes SET estado_pago = 'CONDONADO' WHERE id_consumo = 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo UPDATE';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        DELETE FROM consumos_pendientes WHERE id_consumo = 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo DELETE';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        PERFORM password_hash FROM usuarios LIMIT 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo leer password_hash';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        PERFORM telefono FROM clientes LIMIT 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo leer telefono real';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    SELECT count(*) INTO v_n FROM vw_clientes_enmascarado;

    RESET ROLE;
END
$do$;

DO $do$
DECLARE
    v_id    INT;
    v_audit INT;
BEGIN
    BEGIN
        SET LOCAL ROLE app_user1;

        INSERT INTO productos_recepcion (nombre, categoria, precio_unitario)
        VALUES ('PRUEBA_READWRITE_SH', 'AGUA', 1);

        SELECT id_consumo INTO v_id FROM consumos_pendientes
        WHERE estado_pago = 'PENDIENTE' ORDER BY id_consumo LIMIT 1;

        UPDATE consumos_pendientes SET estado_pago = 'CONDONADO' WHERE id_consumo = v_id;

        RESET ROLE;

        SELECT count(*) INTO v_audit FROM auditoria_consumos
        WHERE id_consumo = v_id AND es_condonacion;

        IF v_audit < 1 THEN
            RAISE EXCEPTION 'FALLO: trigger de auditoria no registro la condonacion';
        END IF;

        RAISE EXCEPTION 'rollback de pruebas' USING ERRCODE = 'P0001';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;
END
$do$;
SQL

printf 'Pruebas de seguridad completadas\n'
