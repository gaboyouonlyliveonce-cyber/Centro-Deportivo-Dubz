# Centro Deportivo DuBz - guia reproducible de la Rama 5

Esta guia describe como levantar el entorno desde un clon limpio, cargar la base, ejecutar los cinco ETL, preparar el grafo y verificar el monitoreo. Corresponde a la rama de trabajo `feature/vga/etl_neo4j_docs_e_inyeccion_datos`.

Estado del esquema documentado: 11 tablas OLTP mas `auditoria_consumos` (12 tablas base), 6 vistas (4 operativas, `vw_clientes_enmascarado` y `vw_usuarios_enmascarado`), tablespace `ts_dubz`, 10 servicios en `docker-compose.yml` y 5 ETL declarados en `etl/parameters.json`.

Diagramas: [indice de diagramas](docs/diagramas/README.md).

## 1. Requisitos

- Docker Engine con plugin `docker compose`; comprobar con `docker compose version`.
- Git, Bash, `curl` y Python 3.
- Memoria suficiente para la JVM de Spark: el perfil `local[2]` usa `driver_memory = 1g` segun [Dockerfile](Dockerfile).
- Puertos libres en el host: `5432`, `3000`, `4005`, `4566`, `7474`, `7687`, `8080`, `8888`, `9090` y `4040`.
- No se requiere Kubernetes, Terraform, Airflow, PgBouncer ni servicios de AWS reales.

La definicion de servicios esta en [docker-compose.yml](docker-compose.yml) y la configuracion sin secretos en [.env.example](.env.example).

## 2. Clon limpio y configuracion local

```bash
git clone URL_DEL_REPOSITORIO Centro-Deportivo-Dubz
cd Centro-Deportivo-Dubz
cp .env.example .env
chmod 600 .env
```

Editar `.env` con valores propios. No se muestran ni se versionan valores reales: `.env` esta excluido en `.gitignore`. Dos restricciones que deben respetarse al editarlo:

- `POSTGRES_ETL_PASSWORD` debe ser igual a `REPORTING_USER_PASSWORD`, porque [scripts/security/asignar_passwords.sh](scripts/security/asignar_passwords.sh) lo valida antes de asignar contraseñas.
- La contraseña de Neo4j debe tener al menos 8 caracteres.

La documentacion de referencia del repositorio esta en [docs/estructura_repositorio.md](docs/estructura_repositorio.md) y el desarrollo de la miscelanea en [docs/miscelanea_3.md](docs/miscelanea_3.md).

## 3. Permisos de directorios

Los directorios generados por contenedores no se versionan. El siguiente script los crea y les asigna el propietario correcto; usa `sudo` si esta disponible y, si no, un contenedor auxiliar:

```bash
bash scripts/infra/preparar_directorios.sh
```

Los UID `999` y `7474` corresponden a los usuarios internos de las imagenes `postgres:16` y `neo4j:5`. `tablespaces/` debe quedar vacio porque PostgreSQL exige que el directorio del tablespace este vacio; por eso no se versiona `.gitkeep`. No se conceden privilegios de base de datos adicionales.

## 4. Construccion y arranque

```bash
docker compose build pyspark
docker compose up -d
docker compose ps
```

`docker compose build pyspark` es obligatorio porque [Dockerfile](Dockerfile) incorpora los JAR de PostgreSQL, Iceberg y AWS, ademas del driver Python de Neo4j. El arranque crea la red bridge `gabo-dubz` y los volumenes `pgdata`, `grafana_data` y `databasus_data`.

## 5. Orden real de los scripts SQL

Cuando `pgdata` esta vacio, el entrypoint de PostgreSQL ejecuta `/docker-entrypoint-initdb.d` en orden alfabetico. El orden implementado es:

| Orden | Script | Efecto |
| :--- | :--- | :--- |
| 1 | [01_schema_centro_deportivo.sql](database/01_schema_centro_deportivo.sql) | 11 tablas OLTP, 4 vistas operativas, roles de negocio, triggers e indices de afinacion. |
| 2 | [02_seed_datos.sql](database/02_seed_datos.sql) | Datos ficticios de clientes, planes, consumos, entrenamientos y asistencias. |
| 3 | [02z_tablespaces.sql](database/02z_tablespaces.sql) | Crea `ts_dubz` y mueve `historial_marcas_clientes` a ese tablespace. |
| 4 | [03_dcl_roles_seguridad.sql](database/03_dcl_roles_seguridad.sql) | `pgcrypto`, bcrypt, enmascaramiento, `auditoria_consumos`, RBAC y las 2 vistas enmascaradas. |
| 5 | [03z_asignar_passwords_initdb.sh](database/03z_asignar_passwords_initdb.sh) | Asigna contraseñas a `reporting_user1` y `app_user1` desde variables de entorno, sin imprimirlas; el sufijo `z` garantiza que se ejecute después de `03_dcl`. |
| 6 | [04_indices_optimizacion.sql](database/04_indices_optimizacion.sql) | Carga masiva de 100000 filas sinteticas e `EXPLAIN (ANALYZE, BUFFERS)` antes y despues del indice parcial. |

El prefijo `02z` garantiza que el tablespace se cree despues de la tabla que lo usa y antes de la seguridad. Si el volumen `pgdata` ya existe, estos scripts no se repiten; no se sugiere borrar volumenes sin confirmacion previa.

Comprobacion del resultado, cargando variables sin imprimirlas:

```bash
set -a; source .env; set +a
docker exec -u postgres postgres psql -d "$POSTGRES_DB" -Atc \
  "SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'"
docker exec -u postgres postgres psql -d "$POSTGRES_DB" -Atc \
  "SELECT count(*) FROM information_schema.views WHERE table_schema='public'"
docker exec -u postgres postgres psql -d "$POSTGRES_DB" -Atc \
  "SELECT spcname FROM pg_tablespace WHERE spcname='ts_dubz'"
```

Esperado: `12` tablas base, `6` vistas y `ts_dubz`. La salida real de optimizacion quedo registrada en [docs/evidencias/05_salida_final.txt](docs/evidencias/05_salida_final.txt).

Las contraseñas iniciales se asignan dentro del propio `initdb`; el script manual queda como reparacion y las pruebas de privilegios se ejecutan despues del arranque:

```bash
bash scripts/security/asignar_passwords.sh
bash scripts/security/pruebas_seguridad.sh
```

Para los secretos de MiniStack, copiar [scripts/security/dubz_creds.json.example](scripts/security/dubz_creds.json.example) a `dubz_creds.json`, completarlo localmente y ejecutar [scripts/security/crear_secretos_ministack.sh](scripts/security/crear_secretos_ministack.sh). Ese archivo tambien esta ignorado por Git.

## 6. Ejecucion de los 5 ETL

[etl/run.py](etl/run.py) lee [etl/parameters.json](etl/parameters.json) a traves de [etl/config.py](etl/config.py), de modo que ningun secreto queda escrito en el codigo. La cuenta de extraccion es `reporting_user1` y solo lee tablas permitidas y las dos vistas enmascaradas.

```bash
docker exec -i pyspark python /app/etl/run.py
docker exec -i pyspark python /app/etl/run.py --solo ProgresoAtletasETL
docker exec -i pyspark python /app/etl/run.py --params /app/etl/parameters.json
```

| ETL | Tabla destino | Particion |
| :--- | :--- | :--- |
| `IngresosRecepcionMensualETL` | `fact_ingresos_recepcion_mensual` | `categoria` |
| `RetencionMembresiasETL` | `fact_retencion_membresias` | `nombre_plan` |
| `ProgresoAtletasETL` | `fact_progreso_atletas` | sin particion |
| `CargaEntrenamientosCoachETL` | `fact_entrenamientos_bloques` | `tipo_bloque` |
| `ResumenClientes360ETL` | `dim_clientes_360` | `estado_membresia` |

Cada ETL escribe Parquet Snappy en `data_lake/curated`, Parquet en `s3a://lakehouse-centro-deportivo/parquet` y una tabla en `lakehouse.centro_deportivo`. El orquestador cuenta filas en los tres destinos e imprime `[OK]` o `[FALLO]` por pipeline. Una corrida anterior quedo en [docs/evidencias/03_etl_salida.txt](docs/evidencias/03_etl_salida.txt); las cifras de ese archivo son evidencia historica, no un resultado garantizado de una ejecucion nueva.

## 7. Carga de grafo en Neo4j

La carga se hace desde `pyspark` con [notebooks/cargar_grafo.py](notebooks/cargar_grafo.py), que consulta PostgreSQL con `psycopg2` y envia lotes al driver oficial de Neo4j. El script lee las sentencias canonicas de [neo4j/dubz_grafo.cypher](neo4j/dubz_grafo.cypher) montado en `/app/neo4j/dubz_grafo.cypher`: 4 constraints y 7 bloques `UNWIND $batch` con `MERGE` para los nodos `Cliente`, `HorarioClase`, `Coach` y `Producto` y las relaciones `ASISTE_A`, `IMPARTIDA_POR` y `CONSUME`. El nombre de `Cliente` se escribe como `CLI-<id_cliente>`; el grafo no guarda nombre real, telefono, correo ni hash de contrasena.

```bash
set -a; source .env; set +a
docker compose exec -T pyspark python /home/jovyan/cargar_grafo.py --solo-conteos
docker compose exec -T pyspark python /home/jovyan/cargar_grafo.py
docker compose exec -T pyspark python /home/jovyan/cargar_grafo.py --batch-size 500
```

Compose monta `${PATH_JUPYTER}` (por defecto `./notebooks`) en `/home/jovyan` y `./neo4j` en `/app/neo4j`, de ahi las rutas del script y del archivo Cypher. El orden de carga es `coaches`, `horarios`, `clientes`, `productos`, `asiste_a`, `impartida_por` y `consume`; `MERGE` hace idempotente una segunda ejecucion. La verificacion historica, con conteos antes y despues, esta en [neo4j/verificacion_grafo.md](neo4j/verificacion_grafo.md); la comparacion literal script/archivo ya no aplica porque el script consume directamente el archivo canonico.

La interfaz HTTP de Neo4j queda en `http://localhost:7474`. El puerto Bolt `7687` tambien se expone en el host segun la tabla siguiente.

## 8. Uso de `ingesta/inyectar.py`

El cargador [ingesta/inyectar.py](ingesta/inyectar.py) usa `psycopg2`, acepta `--simular` y ejecuta cada carga en una sola transaccion. Los archivos de entrada se toman de `ingesta/entrada/` o de un directorio pasado con `--input-dir`. Ejemplo sobre la base de pruebas, sin imprimir secretos:

```bash
set -a; source .env; set +a
cp ingesta/ejemplos/*.csv ingesta/entrada/
docker compose exec -T pyspark python /app/ingesta/inyectar.py \
  --input-dir /app/ingesta/entrada \
  --dbname centro_deportivo --host postgres --port 5432 \
  --user "$POSTGRES_USER" --simular
```

La ejecucion real se obtiene quitando `--simular`. El loader valida bcrypt con costo minimo 12, rechaza duplicados internos, por defecto desactiva y reactiva `trg_antes_insertar_consumo` dentro de la transaccion (`--permitir-trigger-consumos` lo mantiene activo), respeta la regla de 60 minutos, no inserta la columna generada `subtotal`, reajusta secuencias con `setval` y ejecuta `ANALYZE`. Las plantillas estan en [ingesta/plantillas/](ingesta/plantillas/), los datos ficticios en [ingesta/ejemplos/](ingesta/ejemplos/) y el caso erroneo en [ingesta/ejemplos/usuarios_erroneo.csv](ingesta/ejemplos/usuarios_erroneo.csv). La bitacora queda en [ingesta/bitacora/](ingesta/bitacora/) sin PII ni contrasenas; las nuevas se ignoran en Git y las seis historicas permanecen versionadas. Las cuatro pruebas ejecutadas (simulacion, carga, repeticion idempotente y rollback por CSV erroneo) estan documentadas con salida real en [ingesta/evidencia_pruebas.md](ingesta/evidencia_pruebas.md).

## 9. Puertos y servicios

| Servicio | Contenedor | Puerto en el host | Funcion |
| :--- | :--- | :--- | :--- |
| `postgres` | `postgres` | `5432` | OLTP, 12 tablas base y 6 vistas. |
| `pgloader` | generado por Compose | sin publicar | Carga inicial desde [database/creacion.load](database/creacion.load). |
| `postgres-exporter` | `postgres-exporter` | `9187` solo en la red interna | Metricas de PostgreSQL para Prometheus. |
| `prometheus` | `prometheus` | `9090` | Recoleccion y consulta de metricas. |
| `grafana` | `grafana` | `3000` | Datasource provisionado; dashboards (8 paneles) `PENDIENTE MANUAL`, SQL verificado por CLI. |
| `databasus` | `databasus` | `4005` | Respaldo y restauracion; GUI pendiente de configuracion manual segun [scripts/monitoring/databasus_backup_guia.md](scripts/monitoring/databasus_backup_guia.md). |
| `neo4j` | `neo4j` | `7474` HTTP, `7687` Bolt | Grafo con Cypher. |
| `ministack` | `ministack` | `4566` | S3 y Secrets Manager locales. |
| `stackport` | `stackport` | `8080` | Explorador de MiniStack. |
| `pyspark` | `pyspark` | `8888` Jupyter, `4040` Spark UI | Ejecucion de los 5 ETL. |

Los servicios `postgres-exporter` y `pgloader` no exponen puerto al host: se alcanzan dentro de `gabo-dubz`. Si algun puerto esta ocupado por otro proyecto, se requiere confirmacion antes de detener contenedores ajenos.

## 10. Verificacion de Prometheus

[prometheus.yml](prometheus.yml) define dos jobs: `prometheus` y `postgres-exporter`, con intervalo de 15 segundos.

```bash
set -a; source .env; set +a
curl -fsS http://localhost:9090/-/healthy
curl -fsS http://localhost:9090/api/v1/targets | python3 -c \
  'import json,sys; d=json.load(sys.stdin); print([(t["labels"]["job"], t["health"]) for t in d["data"]["activeTargets"]])'
curl -fsS 'http://localhost:9090/api/v1/query?query=pg_up' | python3 -c \
  'import json,sys; print(json.load(sys.stdin)["data"]["result"])'
```

Esperado: el primer comando responde `OK`, los targets aparecen como `[('prometheus', 'up'), ('postgres-exporter', 'up')]` y `pg_up` devuelve un resultado despues del primer scrape. Las consultas de negocio y operativas para tableros estan en [scripts/monitoring/queries_grafana.sql](scripts/monitoring/queries_grafana.sql); la comparacion de planes en [scripts/monitoring/optimizacion_explain.sql](scripts/monitoring/optimizacion_explain.sql).

## 11. Mapeo de nombres frente al informe `05_informe_miscelanea3.pdf`

| Nombre usado en el informe | Archivo actual | Observacion |
| :--- | :--- | :--- |
| `database/04_seguridad_miscelanea.sql` | [database/03_dcl_roles_seguridad.sql](database/03_dcl_roles_seguridad.sql) | Renombrado para ocupar el cuarto lugar del orden real de initdb. |
| `database/05_optimizacion_miscelanea.sql` | [database/04_indices_optimizacion.sql](database/04_indices_optimizacion.sql) | Renombrado como script final de optimizacion. |
| `database/02b_tablespaces.sql` | [database/02z_tablespaces.sql](database/02z_tablespaces.sql) | El sufijo `z` lo situa despues de `02_seed_datos.sql`. |
| `database/03_datos_masivos.sql` | Integrado en [database/04_indices_optimizacion.sql](database/04_indices_optimizacion.sql) | No existe como archivo independiente; se elimino para duplicar la carga masiva. |
| `scripts/asignar_passwords.ps1` | [scripts/security/asignar_passwords.ps1](scripts/security/asignar_passwords.ps1) | Movido a `scripts/security/`; existe ademas la version `.sh`. |
| `scripts/pruebas_seguridad.ps1` | [scripts/security/pruebas_seguridad.ps1](scripts/security/pruebas_seguridad.ps1) | Movido a `scripts/security/`; existe ademas la version `.sh`. |
| `scripts/optimizacion_explain.sql` | [scripts/monitoring/optimizacion_explain.sql](scripts/monitoring/optimizacion_explain.sql) | Movido a `scripts/monitoring/`. |
| `scripts/queries_grafana.sql` | [scripts/monitoring/queries_grafana.sql](scripts/monitoring/queries_grafana.sql) | Consultas operativas y de negocio en `scripts/monitoring/`. |
| `scripts/databasus_backup_guia.md` | [scripts/monitoring/databasus_backup_guia.md](scripts/monitoring/databasus_backup_guia.md) | Guia de respaldo en `scripts/monitoring/`. |
| `scripts/crear_secretos_ministack.sh`, `scripts/leer_secreto_boto3.py` | [scripts/security/crear_secretos_ministack.sh](scripts/security/crear_secretos_ministack.sh), [scripts/security/leer_secreto_boto3.py](scripts/security/leer_secreto_boto3.py) | Utilidades de secretos en `scripts/security/`. |

El informe tambien describe una replica WAL de lectura. En este entorno local no existe ese servicio: el ETL lee directamente de `postgres` con `reporting_user1`, y la parametrizacion permite cambiar `POSTGRES_HOST` sin modificar los cinco pipelines, como se explica en [docs/miscelanea_3.md](docs/miscelanea_3.md).

## 12. Diagramas

- [Arquitectura](docs/diagramas/arquitectura.md)
- [Casos de uso](docs/diagramas/casos_de_uso.md)
- [Procesos](docs/diagramas/procesos.md)
- [Secuencia](docs/diagramas/secuencia.md)
- [Entidad-relacion](docs/diagramas/entidad_relacion.md)
