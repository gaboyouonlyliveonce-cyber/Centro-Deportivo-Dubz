# Estructura del repositorio Centro Deportivo DuBz

Este documento fija la ubicación convencional de los archivos del proyecto después de la reordenación de carpetas. Las rutas son relativas a la raíz del repositorio.

## Mapa de directorios

| Ruta | Contenido |
| :--- | :--- |
| `database/` | DDL, semilla, cargas tablespace, DCL de seguridad e índices/optimización. Los scripts que empiezan con `01_`, `02_`, `02z_`, `03_`, `03b_` y `04_` conservan ese orden de ejecución. |
| `scripts/infra/` | Preparación de directorios montados y permisos antes de crear volúmenes. |
| `scripts/security/` | Asignación de contraseñas desde `.env`, pruebas de privilegios y verificación de integración MiniStack. |
| `scripts/monitoring/` | Medición `EXPLAIN (ANALYZE, BUFFERS)` y consultas de verificación para Prometheus/Grafana. |
| `etl/` | Pipelines PySpark, parametros externalizados y orquestación local. |
| `notebooks/` | Cuadernos Jupyter y análisis exploratorio. |
| `ingesta/` | Archivos de entrada del ETL; los datos crudos locales se ignoran y se versiona solo `.gitkeep`. |
| `neo4j/` | Datos, logs e import del grafo. `plugins/` queda fuera del índice Git. |
| `docs/` | Documentación del proyecto, evidencias y diagramas. |
| `tablespaces/` | Directorio local del tablespace; se crea en el host y no se versionan sus contenidos. |
| `data_lake/` | Salida Parquet/Iceberg local; se ignora y se versiona solo `.gitkeep`. |

## Archivos de referencia

| Archivo | Uso |
| :--- | :--- |
| `database/01_schema_centro_deportivo.sql` | Esquema OLTP. |
| `database/02_seed_datos.sql` | Datos semilla ficticios. |
| `database/02z_tablespaces.sql` | Declaración del tablespace `ts_dubz`; el sufijo `z` lo sitúa después de `02_seed_datos.sql`. |
| `database/03_dcl_roles_seguridad.sql` | Roles `reporting_user1` y `app_user1`, permisos y `GRANT pg_read_all_stats` autorizado por el usuario. |
| `database/03z_asignar_passwords_initdb.sh` | Asignación automática de contraseñas durante `initdb` desde variables de entorno; el sufijo `z` lo sitúa después de `03_dcl_roles_seguridad.sql`. |
| `database/04_indices_optimizacion.sql` | Carga masiva y evidencia de optimización de la Sección 2.2. |
| `scripts/infra/preparar_directorios.sh` | Crea `tablespaces/` y `neo4j/{data,logs,import,plugins}` con propietario esperado por los contenedores. |
| `scripts/security/asignar_passwords.ps1` | Lee `.env` desde la raíz del repositorio y asigna contraseñas sin imprimirlas. |
| `scripts/security/pruebas_seguridad.ps1` | Pruebas en vivo de privilegios contra PostgreSQL. |
| `scripts/monitoring/optimizacion_explain.sql` | Comparación de planes antes/después de índices. |

## Convenciones

- `.env` es local, con modo `600` y está ignorado por Git; nunca se imprime ni se versiona.
- Los JAR de `neo4j/plugins/`, los datos de `neo4j/data/`, `neo4j/logs/`, `tablespaces/`, `data_lake/` y `ingesta/entrada/` son generados o locales y no se versionan.
- Los enlaces entre documentos usan rutas relativas; no se usan rutas absolutas de una máquina concreta.
- Los scripts compartidos se modifican solo en el orden definido por el plan de ramas para evitar conflictos entre integraciones.
- Los archivos de `docs/evidencias/` son registros históricos en UTF-8; las ejecuciones vigentes se resumen en `analisis/REPORTE_EJECUCION.md`.

## Cambios de esta reordenación

- `database/04_seguridad_miscelanea.sql` → `database/03_dcl_roles_seguridad.sql`.
- `database/05_optimizacion_miscelanea.sql` → `database/04_indices_optimizacion.sql`.
- `scripts/asignar_passwords.ps1` → `scripts/security/asignar_passwords.ps1`.
- `scripts/pruebas_seguridad.ps1` → `scripts/security/pruebas_seguridad.ps1`.
- `scripts/optimizacion_explain.sql` → `scripts/monitoring/optimizacion_explain.sql`.
