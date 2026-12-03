#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

directories=(
  "$repo_root/tablespaces"
  "$repo_root/neo4j/data"
  "$repo_root/neo4j/logs"
  "$repo_root/neo4j/import"
  "$repo_root/neo4j/plugins"
  "$repo_root/notebooks"
  "$repo_root/data_lake/curated"
  "$repo_root/ingesta/entrada"
  "$repo_root/ingesta/bitacora"
  "$repo_root/ingesta/ejemplos"
  "$repo_root/ingesta/plantillas"
)

mkdir -p "${directories[@]}"

if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
  sudo chown 999:999 "$repo_root/tablespaces"
  sudo chmod 700 "$repo_root/tablespaces"
  sudo chown 7474:7474 "$repo_root/neo4j/data" "$repo_root/neo4j/logs" "$repo_root/neo4j/import"
  sudo chmod 770 "$repo_root/neo4j/data" "$repo_root/neo4j/logs" "$repo_root/neo4j/import"
else
  docker run --rm -v "$repo_root/tablespaces:/destino" alpine:3 sh -c 'chown 999:999 /destino && chmod 700 /destino'
  docker run --rm -v "$repo_root/neo4j/data:/destino" alpine:3 sh -c 'chown 7474:7474 /destino && chmod 770 /destino'
  docker run --rm -v "$repo_root/neo4j/logs:/destino" alpine:3 sh -c 'chown 7474:7474 /destino && chmod 770 /destino'
  docker run --rm -v "$repo_root/neo4j/import:/destino" alpine:3 sh -c 'chown 7474:7474 /destino && chmod 770 /destino'
fi

chmod -R u+rwX "$repo_root/notebooks" "$repo_root/data_lake" "$repo_root/ingesta"

printf 'Directorios preparados para los contenedores\n'
