# Diagrama de casos de uso

```mermaid
flowchart LR
    subgraph Actores["Actores"]
        DBA["DBA"]
        REC["Recepcion"]
        HC["Head Coach"]
        COACH["Coach"]
        ATL["Atleta"]
        BI["Analista o BI"]
        MON["Operaciones"]
    end

    subgraph Casos["Casos de uso del sistema"]
        UC1("Mantener esquema, ts_dubz, roles y grants")
        UC2("Registrar consumos y auditar condonaciones")
        UC3("Publicar entrenamientos de 60 minutos y 4 bloques")
        UC4("Reservar y registrar asistencia a clases")
        UC5("Consultar vistas operativas y vistas enmascaradas")
        UC6("Ejecutar los 5 ETL y verificar Parquet, S3 e Iceberg")
        UC7("Cargar el grafo en Neo4j con UNWIND y MERGE")
        UC8("Inyectar datos de entrada desde ingesta")
        UC9("Monitorear exporter, Prometheus, Grafana y Databasus")
    end

    DBA --> UC1
    REC --> UC2
    REC --> UC5
    HC --> UC3
    COACH --> UC5
    ATL --> UC4
    ATL --> UC5
    BI --> UC6
    BI --> UC7
    MON --> UC8
    MON --> UC9

    UC1 --> OLTP[("postgres<br/>12 tablas base y 6 vistas")]
    UC2 --> AUD[("auditoria_consumos<br/>trigger inmutable")]
    UC3 --> OLTP
    UC4 --> OLTP
    UC5 --> MASK[["vw_clientes_enmascarado<br/>vw_usuarios_enmascarado"]]
    UC6 --> SPARK["pyspark<br/>5 ETL"]
    UC7 --> NEO["neo4j"]
    UC8 --> ING[["ingesta/entrada<br/>ingesta/bitacora"]]
    UC9 --> MONITOR["prometheus, grafana<br/>postgres-exporter, databasus"]
    SPARK --> LAKE[["Parquet local<br/>S3 e Iceberg en ministack"]]
    MASK --> SPARK
```

Los casos UC1 a UC5 se apoyan en las 11 tablas OLTP, `auditoria_consumos` y las seis vistas definidas en `database/01_schema_centro_deportivo.sql` y `database/03_dcl_roles_seguridad.sql`. UC6 usa los cinco pipelines declarados en `etl/parameters.json`; UC8 queda sujeto a la disponibilidad de `ingesta/inyectar.py`, que no está versionado en esta rama.
