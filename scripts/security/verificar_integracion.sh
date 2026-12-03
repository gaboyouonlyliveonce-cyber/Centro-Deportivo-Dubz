#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
ENV_FILE="${ROOT_DIR}/.env"

[[ -f "${ENV_FILE}" ]] || { printf 'Falta %s\n' "${ENV_FILE}" >&2; exit 1; }

set -a
source "${ENV_FILE}"
set +a

printf '%s\n' '=== PERMISOS DE VISTAS ==='
docker exec -i -u postgres postgres psql \
    -v ON_ERROR_STOP=1 \
    -d "${POSTGRES_DB}" <<'SQL'
SELECT has_table_privilege('readonly', 'vw_clientes_enmascarado', 'SELECT') AS clientes_enmascarado_ok,
       has_table_privilege('readonly', 'vw_usuarios_enmascarado', 'SELECT') AS usuarios_enmascarado_ok,
       has_table_privilege('readonly', 'vw_marcas_actuales_clientes', 'SELECT') AS marcas_actuales_ok,
       has_table_privilege('readonly', 'vw_entrenamiento_completo', 'SELECT') AS entrenamiento_completo_ok,
       has_table_privilege('readonly', 'vw_estado_cuenta_recepcion', 'SELECT') AS estado_cuenta_bloqueada,
       has_table_privilege('readonly', 'vw_recordatorios_membresia', 'SELECT') AS recordatorios_bloqueada;

DO $do$
BEGIN
    IF NOT has_table_privilege('readonly', 'vw_clientes_enmascarado', 'SELECT')
       OR NOT has_table_privilege('readonly', 'vw_usuarios_enmascarado', 'SELECT')
       OR NOT has_table_privilege('readonly', 'vw_marcas_actuales_clientes', 'SELECT')
       OR NOT has_table_privilege('readonly', 'vw_entrenamiento_completo', 'SELECT') THEN
        RAISE EXCEPTION 'FALLO: faltan GRANT SELECT sobre vistas no sensibles';
    END IF;

    IF has_table_privilege('readonly', 'vw_estado_cuenta_recepcion', 'SELECT')
       OR has_table_privilege('readonly', 'vw_recordatorios_membresia', 'SELECT') THEN
        RAISE EXCEPTION 'FALLO: vista sensible accesible por readonly';
    END IF;

    SET LOCAL ROLE reporting_user1;
    PERFORM count(*) FROM vw_clientes_enmascarado;
    PERFORM count(*) FROM vw_usuarios_enmascarado;
    PERFORM count(*) FROM vw_marcas_actuales_clientes;
    PERFORM count(*) FROM vw_entrenamiento_completo;
    RESET ROLE;
END
$do$;
SQL

printf '%s\n' '=== ENDPOINT HOST ==='
MINISTACK_HOST_ENDPOINT='http://localhost:4566' \
    python3 "${SCRIPT_DIR}/leer_secreto_boto3.py"

printf '%s\n' '=== ENDPOINT CONTENEDOR ==='
docker compose -f "${ROOT_DIR}/docker-compose.yml" --project-directory "${ROOT_DIR}" \
    exec -T pyspark python - < "${SCRIPT_DIR}/leer_secreto_boto3.py"

printf '%s\n' 'Verificación integrada completada'
