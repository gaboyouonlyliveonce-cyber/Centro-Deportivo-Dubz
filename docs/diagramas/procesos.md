# Diagrama de procesos

```mermaid
flowchart TD
    A["Clon limpio del repositorio"] --> B["Copiar .env.example a .env<br/>sin publicar valores"]
    B --> C["scripts/infra/preparar_directorios.sh<br/>tablespaces, neo4j, data_lake e ingesta"]
    C --> D["docker compose build pyspark"]
    D --> E["docker compose up -d"]
    E --> F{"Volumen pgdata vacio?"}
    F -->|"si"| G["initdb.d ejecuta SQL en orden alfabetico"]
    F -->|"no"| H["No se repiten los scripts de initdb"]
    G --> S1["01_schema_centro_deportivo.sql<br/>11 tablas, 4 vistas, roles de negocio"]
    S1 --> S2["02_seed_datos.sql<br/>datos ficticios"]
    S2 --> S3["02z_tablespaces.sql<br/>ts_dubz sobre historial_marcas_clientes"]
    S3 --> S4["03_dcl_roles_seguridad.sql<br/>auditoria_consumos, 2 vistas enmascaradas, roles"]
    S4 --> S4b["03z_asignar_passwords_initdb.sh<br/>contrasenas iniciales desde .env"]
    S4b --> S5["04_indices_optimizacion.sql<br/>carga masiva de 100000 filas y EXPLAIN"]
    S5 --> I["scripts/security: pruebas y verificacion"]
    H --> I
    I --> J["Verificar 12 tablas base y 6 vistas"]
    J --> K["docker exec -i pyspark python /app/etl/run.py<br/>5 ETL con verificacion"]
    K --> L["cargar_grafo.py + dubz_grafo.cypher<br/>UNWIND y MERGE en neo4j"]
    L --> M["ingesta/inyectar.py<br/>contrato previsto no versionado"]
    M --> N["Verificacion continua<br/>Prometheus, Grafana y Databasus"]
```

El orden de ejecución es el orden real impuesto por `/docker-entrypoint-initdb.d` en `docker-compose.yml`: `01_schema`, `02_seed`, `02z_tablespaces`, `03_dcl`, `03z_asignar_passwords_initdb.sh` y `04_indices`. Los sufijos `z` evitan que la colación del contenedor ejecute `02b`/`03b` antes que sus SQL dependientes. La rama conserva `postgres-exporter` porque el plan lo exige, aunque el informe de la miscelánea no lo enumerara.
