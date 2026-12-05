# Diagrama de arquitectura

```mermaid
flowchart TB
    Cliente["Cliente o atleta"] --> App["Aplicacion y recepcion"]
    DBA["DBA y analista"] --> Ops["Docker Compose y scripts"]

    subgraph Compose["docker-compose.yml - red bridge gabo-dubz - 10 servicios"]
        PG[("postgres:5432<br/>PostgreSQL 16")]
        LOADER["pgloader<br/>database/creacion.load"]
        EXP["postgres-exporter:9187<br/>solo red interna"]
        PROM["prometheus:9090"]
        GRAF["grafana:3000"]
        DBUS["databasus:4005"]
        NEO["neo4j:7474 y 7687"]
        MINI["ministack:4566"]
        PORT["stackport:8080"]
        SPARK["pyspark:8888 y 4040<br/>PySpark 3.5 y Jupyter"]
    end

    subgraph OLTP["Nucleo transaccional en postgres"]
        T12[["12 tablas base<br/>11 OLTP mas auditoria_consumos"]]
        V6[["6 vistas<br/>4 operativas mas 2 enmascaradas"]]
        TS[("ts_dubz<br/>historial_marcas_clientes")]
    end

    subgraph Pipelines["5 ETL en pyspark"]
        E1["IngresosRecepcionMensualETL"]
        E2["RetencionMembresiasETL"]
        E3["ProgresoAtletasETL"]
        E4["CargaEntrenamientosCoachETL"]
        E5["ResumenClientes360ETL"]
    end

    subgraph Lakehouse["Capa analitica"]
        PQ[("data_lake/curated<br/>Parquet Snappy particionado")]
        S3[("s3a://lakehouse-centro-deportivo<br/>prefijos parquet e iceberg")]
        ICE[["Iceberg lakehouse.centro_deportivo"]]
    end

    LOADER -->|"carga inicial desde CSV"| PG
    App -->|"INSERT y UPDATE operativos"| PG
    PG --- T12
    T12 --- V6
    T12 --- TS
    PROM -->|"scrape"| EXP
    GRAF --> PROM
    DBUS -->|"respaldos logicos"| PG
    V6 -->|"JDBC con reporting_user1"| SPARK
    T12 -->|"tablas permitidas al rol readonly"| SPARK
    SPARK --- E1
    SPARK --- E2
    SPARK --- E3
    SPARK --- E4
    SPARK --- E5
    E1 --> PQ
    E2 --> PQ
    E3 --> PQ
    E4 --> PQ
    E5 --> PQ
    E1 --> S3
    E2 --> S3
    E3 --> S3
    E4 --> S3
    E5 --> S3
    S3 --- ICE
    PORT --> MINI
    SPARK -->|"Cypher UNWIND y MERGE"| NEO
    Ops -->|"comandos docker compose"| Compose
```

El esquema ilustrado corresponde a los archivos `database/01_schema_centro_deportivo.sql`, `database/02z_tablespaces.sql` y `database/03_dcl_roles_seguridad.sql`. Las 12 tablas base se distribuyen en 11 tablas OLTP mas `auditoria_consumos`; `ts_dubz` contiene `historial_marcas_clientes`.
