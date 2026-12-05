# Diagrama de secuencia

```mermaid
sequenceDiagram
    autonumber
    actor Usuario
    participant C as pyspark
    participant R as etl/run.py
    participant P as postgres
    participant V as vistas enmascaradas
    participant L as data_lake/curated
    participant S as ministack S3
    participant I as Iceberg
    participant N as neo4j

    Usuario->>C: docker exec -i pyspark python /app/etl/run.py
    C->>R: cargar etl/parameters.json con config.py
    R->>S: head_bucket o create_bucket con boto3
    R->>P: JDBC fetchsize=10000 como reporting_user1

    loop 5 ETL declarados
        P->>V: SELECT desde vw_clientes_enmascarado y vw_usuarios_enmascarado
        V-->>R: filas sin PII en claro
        R->>L: escribir Parquet Snappy particionado
        R->>S: escribir s3a://lakehouse-centro-deportivo/parquet
        R->>I: registrar lakehouse.centro_deportivo.tabla
        R->>L: verificar archivos y numero de filas
        R->>S: verificar numero de filas
        R->>I: verificar numero de filas
    end

    R-->>Usuario: estado OK o FALLO por ETL y resumen final

    Usuario->>C: docker compose exec -T pyspark python /home/jovyan/cargar_grafo.py
    C->>P: psycopg2 lee reservas, consumos, horarios y coaches
    C->>N: 4 constraints y 7 bloques UNWIND $batch con MERGE
    N-->>C: conteo de nodos y relaciones
    C-->>Usuario: ANTES, CARGADO por etapa y DESPUES

    Note over Usuario,C: ingesta/inyectar.py no esta versionado en esta rama.<br/>Su interfaz exacta queda pendiente de confirmacion.
```

La secuencia de ETL refleja `etl/run.py`: el bucket se asegura antes de construir la sesión Spark, cada clase `BaseETL` escribe en Parquet local, S3 e Iceberg, y el orquestador cuenta filas en los tres destinos antes de imprimir `[OK]` o `[FALLO]`. La carga de grafo usa `notebooks/cargar_grafo.py` y las sentencias de `neo4j/dubz_grafo.cypher`, sin guardar telefono, correo ni hash de contrasena en Neo4j.
