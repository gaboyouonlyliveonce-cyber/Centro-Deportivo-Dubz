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
: "${REPORTING_USER_PASSWORD:?REPORTING_USER_PASSWORD no definido}"
: "${APP_USER_PASSWORD:?APP_USER_PASSWORD no definido}"

if [[ "${POSTGRES_ETL_PASSWORD:-}" != "${REPORTING_USER_PASSWORD}" ]]; then
    printf 'POSTGRES_ETL_PASSWORD debe ser igual a REPORTING_USER_PASSWORD\n' >&2
    exit 1
fi

docker exec -i -u postgres postgres psql \
    -v ON_ERROR_STOP=1 \
    -v reporting_pass="${REPORTING_USER_PASSWORD}" \
    -v app_pass="${APP_USER_PASSWORD}" \
    -d "${POSTGRES_DB}" <<'SQL'
ALTER ROLE reporting_user1 WITH PASSWORD :'reporting_pass';
ALTER ROLE app_user1 WITH PASSWORD :'app_pass';
SQL

printf 'Contrasenas asignadas desde .env sin imprimir valores\n'
