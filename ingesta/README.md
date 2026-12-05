# Ingesta transaccional DuBz (Rama 5)

Carga CSV a PostgreSQL con una sola transacción, rollback total ante error, idempotencia por PK/contenido, validación bcrypt, manejo de trigger de consumos y reajuste de secuencias.

## Estructura

- `entrada/`: CSV reales para cargar (no versionados; solo `.gitkeep`).
- `plantillas/`: encabezados CSV en orden topológico de FKs.
- `ejemplos/`: datos ficticios válidos y caso erróneo.
- `bitacora/`: registro JSON por carga (sin PII).
- `inyectar.py`: loader transaccional.
- `evidencia_pruebas.md`: salida real de pruebas en vivo.

## Orden topológico (FKs)

1. `usuarios`
2. `clientes`
3. `tipos_membresia`
4. `membresias_clientes`
5. `productos_recepcion`
6. `entrenamientos`
7. `bloques_entrenamiento`
8. `clases_horarios`
9. `historial_marcas_clientes`
10. `consumos_pendientes`
11. `reservas_asistencias`

## Reglas implementadas

- **Una sola transacción**: cualquier error ejecuta `ROLLBACK` total.
- **Idempotencia estricta**: PK existente con mismo contenido se cuenta como rechazada/ya existente; PK existente con contenido distinto detiene la carga y reporta conflicto.
- **Carga por staging**: `COPY` a tablas temporales (`pg_temp`) y luego `INSERT` a tablas reales.
- **Trigger de consumos**: por defecto desactiva `trg_antes_insertar_consumo` dentro de la transacción para carga histórica y lo reactiva en `finally`; `--permitir-trigger-consumos` lo mantiene activo.
- **bcrypt obligatorio**: `usuarios.password_hash` debe cumplir `^\$2[aby]\$(1[2-9]|[2-9][0-9])\$[./A-Za-z0-9]{53}$` (costo >= 12); nunca texto plano.
- **Duplicados internos**: claves naturales repetidas dentro de un mismo CSV se rechazan antes de insertar.
- **Entrenamientos/bloques**: `entrenamientos.duracion_objetivo_min=60`, `fecha_sesion` única; `bloques_entrenamiento.duracion_min` entre 1 y 59 y suma por entrenamiento <= 60.
- **`consumos_pendientes.subtotal`**: columna GENERATED, no se incluye en CSV.
- **Secuencias**: `setval` al máximo ID cargado/existente tras inserción.
- **Post-carga**: `ANALYZE` en tablas de ingesta. Recargas documentadas: Neo4j/ETL.

## Uso

Desde host (con Python 3 + `psycopg2` y acceso a Postgres):

```bash
PGPASSWORD='***' python3 ingesta/inyectar.py --input-dir ingesta/ejemplos --simular
PGPASSWORD='***' python3 ingesta/inyectar.py --input-dir ingesta/entrada
```

Dentro de `pyspark`:

```bash
docker compose -f "docker-compose.yml" --project-directory "." exec -T pyspark \
  python /app/ingesta/inyectar.py --input-dir /app/ingesta/ejemplos --simular \
  --host postgres --port 5432 --dbname centro_deportivo --user "$POSTGRES_USER" --password "$POSTGRES_PASSWORD"
```

El loader carga `.env` antes de aplicar los defaults de `argparse` (ruta `../.env` relativa a `ingesta/`) y también acepta `--env-file`, `--host`, `--port`, `--dbname`, `--user`, `--password`, `--sslmode` y `--permitir-trigger-consumos`.

## Post-carga (documentado)

- `ANALYZE`: ejecutado por el loader al final de la transacción.
- Recarga grafo Neo4j: `docker compose exec -T jupyter python /home/jovyan/cargar_grafo.py` (usa `neo4j/dubz_grafo.cypher` y nombres de cliente seudonimizados `CLI-000001`).
- Recarga ETL/Lakehouse: `docker compose exec -T pyspark python /app/etl/run.py`.

## Bitácora

Cada ejecución escribe `bitacora/carga_<UTC>_pid<PID>.json` con fecha, base, modo, argumentos sin contraseña, archivos, SHA-256, leídas/insertadas/rechazadas y estado. Las bitácoras nuevas se ignoran en Git; las seis históricas permanecen versionadas. No incluye PII ni secretos.
