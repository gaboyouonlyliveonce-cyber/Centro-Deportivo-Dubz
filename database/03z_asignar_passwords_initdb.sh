#!/usr/bin/env bash
set -euo pipefail

: "${POSTGRES_USER:?POSTGRES_USER no definido}"
: "${POSTGRES_DB:?POSTGRES_DB no definido}"
: "${REPORTING_USER_PASSWORD:?REPORTING_USER_PASSWORD no definido}"
: "${APP_USER_PASSWORD:?APP_USER_PASSWORD no definido}"

psql -v ON_ERROR_STOP=1 \
  --username "$POSTGRES_USER" \
  --dbname "$POSTGRES_DB" \
  -v reporting_pass="$REPORTING_USER_PASSWORD" \
  -v app_pass="$APP_USER_PASSWORD" <<'SQL'
ALTER ROLE reporting_user1 WITH PASSWORD :'reporting_pass';
ALTER ROLE app_user1 WITH PASSWORD :'app_pass';
SQL

printf 'Contrasenas iniciales asignadas durante initdb sin imprimir valores\n'
