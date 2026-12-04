````markdown
# 🏋️ Centro Deportivo DuBz

Entorno reproducible de administración de bases de datos, monitoreo, seguridad, grafos y analítica desacoplada para la gestión del **Centro Deportivo DuBz**, orquestado con **Docker Compose**.

**Materia:** Administración de Bases de Datos  
**Profesor:** Josué Castañeda Landa  
**Institución:** Universidad Nacional Autónoma de México  
**Integrantes:** 
    - Guevara Gonzalez Gabriel Rodrigo,
    - Martínez Hernández Ricardo Ramón,
    - Villalobos González Alejandro


---

## 📋 Requisitos

- **Sistema y permisos:** Linux con Git, Bash, Python 3 y Docker (`docker compose version`). El script de preparación requiere `sudo` o acceso a Docker.
- **Recursos:** `pgloader` corre en `linux/amd64` (en equipos ARM funciona por emulación). PySpark usa ~1 GB de RAM para su proceso principal, además del espacio en disco para las imágenes.
- **Puertos libres:** `5432`, `3000`, `4005`, `4566`, `7474`, `7687`, `8080`, `8888`, `9090` y `4040`.

---

## 🐳 Servicios y Puertos

| Servicio | Qué hace | Puerto / URL |
| :--- | :--- | :--- |
| 🐘 **PostgreSQL 16** | Base de datos principal (12 tablas, 6 vistas, tablespace `ts_dubz` y roles). | `5432` |
| ⚡ **pgLoader** | Carga automáticamente los datos iniciales desde SQLite al arrancar. | — |
| 📡 **postgres-exporter** | Envía métricas de PostgreSQL hacia Prometheus. | `9187` (interno) |
| 📈 **Prometheus** | Recolecta métricas del sistema y de la base de datos. | [http://localhost:9090](http://localhost:9090) |
| 📊 **Grafana** | Tableros visuales de negocio y salud de PostgreSQL. | [http://localhost:3000](http://localhost:3000) |
| 🛠️ **Databasus** | Interfaz web para hacer y restaurar respaldos de PostgreSQL. | [http://localhost:4005](http://localhost:4005) |
| 🕸️ **Neo4j 5** | Base de datos de grafos para afinidad de atletas y consumos. | [http://localhost:7474](http://localhost:7474) / Bolt `7687` |
| ☁️ **MiniStack** | Simulador local de AWS (S3 para Data Lake y Secrets Manager). | [http://localhost:4566](http://localhost:4566) |
| ⚙️ **StackPort** | Interfaz web para revisar los recursos de MiniStack. | [http://localhost:8080](http://localhost:8080) |
| 🔥 **PySpark + Jupyter** | Procesamiento ETL hacia Parquet / Apache Iceberg. | [http://localhost:8888](http://localhost:8888) / Spark UI `4040` |

---

## 📂 Estructura del Repositorio

```text
.
├── database/              # Scripts de creación, seguridad, índices, SQLite origen y creacion.load
├── data_lake/             # Carpeta local donde PySpark guarda las tablas en Parquet
├── docs/                  # Diagramas, evidencias y documentación técnica
├── etl/                   # Pipelines de PySpark (BaseETL, parameters.json, run.py)
├── ingesta/               # Cargador adicional de CSVs, plantillas y bitácora
├── neo4j/                 # Consultas Cypher del grafo (dubz_grafo.cypher)
├── notebooks/             # Notebooks y script de carga para Neo4j (cargar_grafo.py)
├── scripts/               # Scripts de infraestructura, monitoreo y seguridad
├── tablespaces/           # Carpeta local para el tablespace físico ts_dubz
├── Dockerfile             # Imagen personalizada de PySpark
├── docker-compose.yml     # Configuración de los 10 servicios
├── prometheus.yml         # Configuración de Prometheus
├── .env.example           # Plantilla de variables de entorno
└── README.md
```

---

## 🚀 Instalación y Arranque

### 1. Descargar el repositorio

```bash
git clone https://github.com/gaboyouonlyliveonce-cyber/Centro-Deportivo-Dubz.git
cd Centro-Deportivo-Dubz
```

### 2. Crear y llenar el archivo `.env`

```bash
cp .env.example .env
```

El archivo `.env.example` es una plantilla con valores de ejemplo (como `cambia_esta_contrasena`). Abre `.env` y **define tus propias contraseñas, usuarios y tokens** antes de continuar.

Asegúrate de que ninguna de estas variables quede vacía:
- **PostgreSQL y ETL:** `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`, `REPORTING_USER_PASSWORD`, `APP_USER_PASSWORD`, `POSTGRES_ETL_USER` y `POSTGRES_ETL_PASSWORD`.
- **Servicios:** `JUPYTER_TOKEN`, `PATH_JUPYTER`, `DATABASUS_NAME`, `DATABASUS_EMAIL`, `DATABASUS_PASSWORD`, `NEO4J_USER` y `NEO4J_PASSWORD` *(mínimo 8 caracteres)*.

> **Importante:** `POSTGRES_ETL_PASSWORD` y `REPORTING_USER_PASSWORD` deben tener **exactamente la misma contraseña** para que PySpark pueda conectarse a PostgreSQL.

### 3. Preparar las carpetas locales y la base origen

```bash
bash scripts/infra/preparar_directorios.sh
```

Este script crea automáticamente las carpetas locales necesarias (`tablespaces/`, `data_lake/` y `neo4j/`) con los permisos correctos.

> **Importante:** Si `database/dubz_centro_deportivo.sqlite` no viene incluido tras el `git clone`, colócalo manualmente en `database/dubz_centro_deportivo.sqlite` antes de encender Docker.

### 4. Construir y encender los servicios

```bash
docker compose build pyspark
docker compose up -d
```

La primera vez que enciendas el proyecto, PostgreSQL creará las tablas automáticamente y `pgloader` cargará los datos desde `database/dubz_centro_deportivo.sqlite`. Antes de pasar a los siguientes pasos, confirma que `pgloader` terminó bien (`Exited (0)`):

```bash
docker compose ps -a
docker compose logs pgloader
```

> **Operación segura y recarga:**
> - Para apagar sin perder datos, usa `docker compose down` (evita `docker compose down -v`, pues borra también Grafana y Databasus).
> - Si necesitas volver a ejecutar `pgloader` desde cero (ya que con el volumen existente no se repite): detén el entorno (`docker compose down`), elimina solo el volumen de PostgreSQL (`docker volume rm centro-deportivo-dubz_pgdata`), vacía `tablespaces/` conservando la carpeta y `.gitkeep` (`docker run --rm -v "$(pwd)/tablespaces:/ts" alpine sh -c 'find /ts -mindepth 1 ! -name ".gitkeep" -delete'`) y vuelve a ejecutar `docker compose up -d`.

---

## ▶️ Ejecutar los Procesos de Analítica y Grafos

Una vez que `pgloader` haya terminado sin errores:

### 1. Correr los 5 pipelines ETL en PySpark

```bash
docker exec -i pyspark python /app/etl/run.py
```

*(Si solo quieres correr uno, usa: `docker exec -i pyspark python /app/etl/run.py --solo ProgresoAtletasETL`.)*

### 2. Cargar el grafo en Neo4j

```bash
docker compose exec -T pyspark python /home/jovyan/cargar_grafo.py
```

> **Nota sobre Grafana:** Los tableros filtran por el mes actual (`CURRENT_DATE`). Como los datos iniciales están fechados al `2026-12-03`, si abres Grafana en otro mes las gráficas de *"mes actual"* aparecerán vacías.

---

## ✅ Verificación Rápida

- **PostgreSQL (12 tablas, 6 vistas y tablespace `ts_dubz`):**
  ```bash
  set -a; source .env; set +a
  docker exec -u postgres postgres psql -d "$POSTGRES_DB" -c "\dt" -c "\dv" -c "\db"
  ```
- **Prometheus:** entra a [http://localhost:9090](http://localhost:9090) o ejecuta:
  ```bash
  curl -fsS 'http://localhost:9090/api/v1/query?query=pg_up'
  ```
- **Más documentación:** revisa `docs/diagramas/README.md` y `docs/estructura_repositorio.md`.
````
