# Evidencia de pruebas - ingesta DuBz

Fecha de ejecución: 2026-11-30 (UTC, entorno de ejecución)
Base desechable: `dubz_ingesta_test` (creada por copia de `centro_deportivo`; **no eliminada**).

Evidencia histórica: los comandos y bitácoras tradicionales de abajo corresponden al loader anterior, antes de centralizar Cypher, seudonimizar el grafo y endurecer `inyectar.py`. La reproducción vigente está en la sección siguiente y también se resume en `analisis/REPORTE_EJECUCION.md`.

## Reproducción final vigente (2026-11-30)

Base desechable: `dubz_ingesta_final`, restaurada desde un `pg_dump -Fc` de `centro_deportivo` limpio. No se eliminó. Las contraseñas se leen de `.env` dentro de `pyspark`; no se pasan en la línea de comandos ni se imprimen.

Comandos ejecutados:

```bash
set -a; source .env >/dev/null 2>&1; set +a
compose="docker compose -f docker-compose.yml --project-directory ."
$compose exec -T pyspark python /app/ingesta/inyectar.py \
  --input-dir /app/ingesta/ejemplos --dbname dubz_ingesta_final \
  --host postgres --port 5432 --user "$POSTGRES_USER" \
  --simular --bitacora-dir /tmp/dubz_bitacora_final
```

La carga real, la repetición y el caso erróneo usaron el mismo comando sin `--simular`; para el caso erróneo se copiaron los CSV a `/tmp/ingesta_error` y se reemplazó `usuarios.csv` por `usuarios_erroneo.csv`.

Salidas reales:

| Prueba | `EXIT` | Resultado | Totales |
| :--- | :-: | :--- | :--- |
| Simulación | 0 | `SIMULACION_ROLLBACK` | `leidas=23, insertadas=23, rechazadas=0` |
| Carga real | 0 | `COMMIT` | `leidas=23, insertadas=23, rechazadas=0` |
| Repetición | 0 | `COMMIT` | `leidas=23, insertadas=0, rechazadas=23` |
| CSV erróneo | 1 | `ERROR_ROLLBACK` | `usuarios.password_hash no cumple formato bcrypt PostgreSQL ($2a$/$2b$/$2y$) con costo >= 12` |

Bitácoras generadas en `/tmp/dubz_bitacora_final/`: `carga_20261130T030944092358Z_pid1628.json`, `carga_20261130T030945746254Z_pid1634.json`, `carga_20261130T030946521453Z_pid1640.json` y `carga_20261130T030947087314Z_pid1653.json`. Las tres primeras registran `trigger_consumos: desactivado_durante_carga`; `argumentos` contiene `permitir_trigger_consumos: false` y rutas, nunca contraseñas. El contenido con la palabra `password` corresponde al mensaje de validación de `password_hash`, no a un valor secreto.

## 1) Simulación (`--simular`, evidencia histórica)

Comando:

```bash
docker compose -f "docker-compose.yml" --project-directory "." exec -T pyspark \
  python /app/ingesta/inyectar.py --input-dir /app/ingesta/ejemplos \
  --dbname dubz_ingesta_test --host postgres --port 5432 \
  --user "$POSTGRES_USER" --password "$POSTGRES_PASSWORD" --simular
```

Salida real:

```json
{
  "resultado": "SIMULACION_ROLLBACK",
  "bitacora": "/app/ingesta/bitacora/carga_20261130T004846Z.json",
  "resumen": [
    {"tabla": "usuarios", "archivo": "usuarios.csv", "read": 4, "inserted": 4, "rejected": 0, "status": "ok"},
    {"tabla": "clientes", "archivo": "clientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "tipos_membresia", "archivo": "tipos_membresia.csv", "read": 1, "inserted": 1, "rejected": 0, "status": "ok"},
    {"tabla": "membresias_clientes", "archivo": "membresias_clientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "productos_recepcion", "archivo": "productos_recepcion.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "entrenamientos", "archivo": "entrenamientos.csv", "read": 1, "inserted": 1, "rejected": 0, "status": "ok"},
    {"tabla": "bloques_entrenamiento", "archivo": "bloques_entrenamiento.csv", "read": 4, "inserted": 4, "rejected": 0, "status": "ok"},
    {"tabla": "clases_horarios", "archivo": "clases_horarios.csv", "read": 1, "inserted": 1, "rejected": 0, "status": "ok"},
    {"tabla": "historial_marcas_clientes", "archivo": "historial_marcas_clientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "consumos_pendientes", "archivo": "consumos_pendientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "reservas_asistencias", "archivo": "reservas_asistencias.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"}
  ],
  "totales": {"leidas": 23, "insertadas": 23, "rechazadas": 0}
}
```

## 2) Carga real

Comando:

```bash
docker compose -f "docker-compose.yml" --project-directory "." exec -T pyspark \
  python /app/ingesta/inyectar.py --input-dir /app/ingesta/ejemplos \
  --dbname dubz_ingesta_test --host postgres --port 5432 \
  --user "$POSTGRES_USER" --password "$POSTGRES_PASSWORD"
```

Salida real:

```json
{
  "resultado": "COMMIT",
  "bitacora": "/app/ingesta/bitacora/carga_20261130T004846Z.json",
  "resumen": [
    {"tabla": "usuarios", "archivo": "usuarios.csv", "read": 4, "inserted": 4, "rejected": 0, "status": "ok"},
    {"tabla": "clientes", "archivo": "clientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "tipos_membresia", "archivo": "tipos_membresia.csv", "read": 1, "inserted": 1, "rejected": 0, "status": "ok"},
    {"tabla": "membresias_clientes", "archivo": "membresias_clientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "productos_recepcion", "archivo": "productos_recepcion.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "entrenamientos", "archivo": "entrenamientos.csv", "read": 1, "inserted": 1, "rejected": 0, "status": "ok"},
    {"tabla": "bloques_entrenamiento", "archivo": "bloques_entrenamiento.csv", "read": 4, "inserted": 4, "rejected": 0, "status": "ok"},
    {"tabla": "clases_horarios", "archivo": "clases_horarios.csv", "read": 1, "inserted": 1, "rejected": 0, "status": "ok"},
    {"tabla": "historial_marcas_clientes", "archivo": "historial_marcas_clientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "consumos_pendientes", "archivo": "consumos_pendientes.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"},
    {"tabla": "reservas_asistencias", "archivo": "reservas_asistencias.csv", "read": 2, "inserted": 2, "rejected": 0, "status": "ok"}
  ],
  "totales": {"leidas": 23, "insertadas": 23, "rechazadas": 0}
}
```

## 3) Repetición de la misma carga (idempotencia)

Comando:

```bash
docker compose -f "docker-compose.yml" --project-directory "." exec -T pyspark \
  python /app/ingesta/inyectar.py --input-dir /app/ingesta/ejemplos \
  --dbname dubz_ingesta_test --host postgres --port 5432 \
  --user "$POSTGRES_USER" --password "$POSTGRES_PASSWORD"
```

Salida real:

```json
{
  "resultado": "COMMIT",
  "bitacora": "/app/ingesta/bitacora/carga_20261130T005013Z.json",
  "resumen": [
    {"tabla": "usuarios", "archivo": "usuarios.csv", "read": 4, "inserted": 0, "rejected": 4, "status": "ok"},
    {"tabla": "clientes", "archivo": "clientes.csv", "read": 2, "inserted": 0, "rejected": 2, "status": "ok"},
    {"tabla": "tipos_membresia", "archivo": "tipos_membresia.csv", "read": 1, "inserted": 0, "rejected": 1, "status": "ok"},
    {"tabla": "membresias_clientes", "archivo": "membresias_clientes.csv", "read": 2, "inserted": 0, "rejected": 2, "status": "ok"},
    {"tabla": "productos_recepcion", "archivo": "productos_recepcion.csv", "read": 2, "inserted": 0, "rejected": 2, "status": "ok"},
    {"tabla": "entrenamientos", "archivo": "entrenamientos.csv", "read": 1, "inserted": 0, "rejected": 1, "status": "ok"},
    {"tabla": "bloques_entrenamiento", "archivo": "bloques_entrenamiento.csv", "read": 4, "inserted": 0, "rejected": 4, "status": "ok"},
    {"tabla": "clases_horarios", "archivo": "clases_horarios.csv", "read": 1, "inserted": 0, "rejected": 1, "status": "ok"},
    {"tabla": "historial_marcas_clientes", "archivo": "historial_marcas_clientes.csv", "read": 2, "inserted": 0, "rejected": 2, "status": "ok"},
    {"tabla": "consumos_pendientes", "archivo": "consumos_pendientes.csv", "read": 2, "inserted": 0, "rejected": 2, "status": "ok"},
    {"tabla": "reservas_asistencias", "archivo": "reservas_asistencias.csv", "read": 2, "inserted": 0, "rejected": 2, "status": "ok"}
  ],
  "totales": {"leidas": 23, "insertadas": 0, "rechazadas": 23}
}
```

Verificación de no duplicación (IDs de prueba >= 900000):

```text
      ?column?       | count 
---------------------+-------
 usuarios            |     4
 clientes            |     2
 consumos_pendientes |     2
(3 rows)
```

## 4) Rollback ante CSV erróneo

Preparación: se copió `ejemplos/` a `/tmp/ingesta_bad` y se reemplazó `usuarios.csv` por `usuarios_erroneo.csv` (password en texto plano, no bcrypt).

Comando:

```bash
docker compose -f "docker-compose.yml" --project-directory "." exec -T pyspark sh -lc \
  'mkdir -p /tmp/ingesta_bad && cp /app/ingesta/ejemplos/*.csv /tmp/ingesta_bad/ && \
   cp /app/ingesta/ejemplos/usuarios_erroneo.csv /tmp/ingesta_bad/usuarios.csv && \
   python /app/ingesta/inyectar.py --input-dir /tmp/ingesta_bad \
   --dbname dubz_ingesta_test --host postgres --port 5432 \
   --user "$POSTGRES_USER" --password "$POSTGRES_PASSWORD"'
```

Salida real:

```json
{
  "resultado": "ERROR_ROLLBACK",
  "error": "usuarios.password_hash no cumple formato bcrypt PostgreSQL ($2a$/$2b$/$2y$)",
  "bitacora": "/app/ingesta/bitacora/carga_20261130T005018Z.json",
  "resumen": []
}
```

Verificación de rollback/no inserción del usuario erróneo:

```text
 count 
-------
     0
(1 row)
```

Consulta: `SELECT count(*) FROM usuarios WHERE username='bad_user';`

## Observaciones

- La base `dubz_ingesta_test` se dejó creada (no se eliminó ni se tocaron volúmenes/datos ajenos).
- Durante la prueba inicial se detectó diferencia de formato hora/fecha entre CSV y DB en la comparación de idempotencia; se ajustó `inyectar.py` para normalizar `time`/fechas y la repetición quedó idempotente.
- El loader desactiva/reactiva `trg_antes_insertar_consumo` dentro de la transacción para cargas históricas de `consumos_pendientes`.
