# 🏋️ Centro Deportivo DuBz

Entorno reproducible de administración de bases de datos, monitoreo, seguridad, grafos y analítica desacoplada para la gestión del **Centro Deportivo DuBz**, orquestado con **Docker Compose**.

**Materia:** Administración de Bases de Datos  
**Profesor:** Josué Castañeda Landa  
**Institución:** Universidad Nacional Autónoma de México  
**Integrantes:**

- Guevara Gonzalez Gabriel Rodrigo
- Martínez Hernández Ricardo Ramón
- Villalobos González Alejandro

---

## 📋 Requisitos

- **Sistema y permisos:** Linux con Git, Bash, Python 3 y Docker (con el plugin `docker compose`). El script de preparación requiere `sudo` o acceso a Docker.
- **Recursos:** PySpark usa cerca de 1 GB de RAM, además del espacio en disco para las imágenes. `pgloader` corre en `linux/amd64`; en equipos ARM funciona por emulación.
- **Puertos libres:** `5432`, `3000`, `4005`, `4566`, `7474`, `7687`, `8080`, `8888`, `9090` y `4040`.

---

## 🐳 Servicios y Puertos

| Servicio | Qué hace | Puerto / URL |
| :--- | :--- | :--- |
| 🐘 **PostgreSQL 16** | Base de datos principal (12 tablas, 6 vistas, tablespace `ts_dubz` y roles). | `5432` |
| ⚡ **pgLoader** | Carga los datos iniciales desde SQLite al arrancar. | — |
| 📡 **postgres-exporter** | Envía métricas de PostgreSQL a Prometheus. | `9187` (interno) |
| 📈 **Prometheus** | Recolecta métricas del sistema y de la base de datos. | [http://localhost:9090](http://localhost:9090) |
| 📊 **Grafana** | Tableros de negocio y de salud de PostgreSQL. | [http://localhost:3000](http://localhost:3000) |
| 🛠️ **Databasus** | Interfaz web para crear y restaurar respaldos de PostgreSQL. | [http://localhost:4005](http://localhost:4005) |
| 🕸️ **Neo4j 5** | Base de datos de grafos para afinidad de atletas y consumos. | [http://localhost:7474](http://localhost:7474) / Bolt `7687` |
| ☁️ **MiniStack** | Simulador local de AWS (S3 para el Data Lake y Secrets Manager). | [http://localhost:4566](http://localhost:4566) |
| ⚙️ **StackPort** | Interfaz web para revisar los recursos de MiniStack. | [http://localhost:8080](http://localhost:8080) |
| 🔥 **PySpark + Jupyter** | Procesamiento ETL hacia Parquet / Apache Iceberg. | [http://localhost:8888](http://localhost:8888) / Spark UI `4040` |

---

## 📂 Estructura del Repositorio

```text
.
├── database/              # Scripts de creación, seguridad e índices; base SQLite de origen y creacion.load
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

### 2. Crear el archivo `.env`

```bash
cp .env.example .env
```

El archivo `.env.example` es una plantilla con las variables que usa el proyecto. Antes de continuar, abre `.env` y reemplaza los valores de ejemplo por los tuyos, con estas reglas:

- Ninguna variable debe quedar vacía.
- `POSTGRES_ETL_PASSWORD` debe ser igual a `REPORTING_USER_PASSWORD`.
- La contraseña de Neo4j debe tener al menos 8 caracteres.
- Evita los caracteres `$`, `#`, comillas y espacios en los valores.

### 3. Preparar las carpetas locales

```bash
bash scripts/infra/preparar_directorios.sh
```

Este script crea las carpetas locales necesarias (`tablespaces/`, `data_lake/` y `neo4j/`) con los permisos correctos.

### 4. Construir y encender los servicios

```bash
docker compose build pyspark
docker compose up -d
```

La carga inicial tarda un par de minutos. Antes de continuar, confirma que `pgloader` terminó correctamente (estado `Exited (0)`):

```bash
docker compose ps -a
docker compose logs pgloader
```

---

## ▶️ Ejecutar los Procesos de Analítica y Grafos

Una vez que `pgloader` haya terminado sin errores:

### 1. Correr los 5 pipelines ETL en PySpark

```bash
docker exec -i pyspark python /app/etl/run.py
```

*(Para correr solo uno: `docker exec -i pyspark python /app/etl/run.py --solo ProgresoAtletasETL`.)*

### 2. Cargar el grafo en Neo4j

```bash
docker compose exec -T pyspark python /home/jovyan/cargar_grafo.py
```

> **Nota sobre Grafana:** los tableros filtran por el mes actual (`CURRENT_DATE`). Como los datos iniciales están fechados al `2026-12-03`, si abres Grafana en otro mes las gráficas de *"mes actual"* aparecerán vacías.

---

## ✅ Verificación Rápida (opcional)

Estas comprobaciones confirman que el entorno quedó bien levantado.

- **PostgreSQL:** deben aparecer 12 tablas, 6 vistas y el tablespace `ts_dubz`.
  ```bash
  set -a; source .env; set +a
  docker exec -u postgres postgres psql -d "$POSTGRES_DB" -c "\dt" -c "\dv" -c "\db"
  ```
- **Prometheus:** la métrica `pg_up` debe valer `1`. Puedes consultarla en [http://localhost:9090](http://localhost:9090) o con:
  ```bash
  curl -fsS 'http://localhost:9090/api/v1/query?query=pg_up'
  ```

---

## 📚 Documentación

Para ver el detalle completo del proyecto, consulta `docs/diagramas/README.md` y `docs/estructura_repositorio.md`.
