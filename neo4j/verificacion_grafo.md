# Verificación real de carga del grafo DuBz

Fecha de la evidencia histórica: 2026-11-29. Rama original: `feature/vga/etl_neo4j_docs_e_inyeccion_datos`.
Script ejecutado dentro de `pyspark`: `/home/jovyan/cargar_grafo.py` (host: `notebooks/cargar_grafo.py`).
Sentencias canónicas: `neo4j/dubz_grafo.cypher`. No se ejecutó ninguna operación Git durante esa verificación.

Estado actual: el script ya no lleva sentencias embebidas; lee `neo4j/dubz_grafo.cypher` desde `/app/neo4j/dubz_grafo.cypher` y genera el nombre del nodo `Cliente` como `CLI-<id_cliente>` (seudónimo, sin nombre/apellido reales). Las salidas tradicionales de abajo son históricas; la reproducción vigente está en la sección siguiente.

## Reproducción final vigente (2026-11-30)

Comandos ejecutados sobre el entorno limpio:

```bash
set -a; source .env >/dev/null 2>&1; set +a
compose="docker compose -f docker-compose.yml --project-directory ."
$compose exec -T pyspark python /home/jovyan/cargar_grafo.py
$compose exec -T pyspark python /home/jovyan/cargar_grafo.py
```

Salida real de las dos corridas:

```text
NEO4J: conectado
ANTES NODOS: Cliente=4, Coach=1, HorarioClase=3, Producto=5
ANTES RELACIONES: ASISTE_A=4, CONSUME=20, IMPARTIDA_POR=3
CARGADO coaches: filas=1 lotes=1
CARGADO horarios: filas=3 lotes=1
CARGADO clientes: filas=4 lotes=1
CARGADO productos: filas=5 lotes=1
CARGADO asiste_a: filas=4 lotes=1
CARGADO impartida_por: filas=3 lotes=1
CARGADO consume: filas=20 lotes=1
DESPUES NODOS: Cliente=4, Coach=1, HorarioClase=3, Producto=5
DESPUES RELACIONES: ASISTE_A=4, CONSUME=20, IMPARTIDA_POR=3
```

`ANTES` y `DESPUES` son idénticos en ambas corridas. El volumen de Neo4j es un montaje local y conservaba el grafo de la corrida anterior; en la primera corrida de esta reproducción los conteos iniciales ya eran iguales a los finales.

Carga del archivo canónico dentro de `pyspark`:

```text
CYPHER_CONSTRAINTS 4
CYPHER_SENTENCIAS 7
CLAVES ['asiste_a', 'clientes', 'coaches', 'consume', 'horarios', 'impartida_por', 'productos']
```

Verificación de seudónimos con `cypher-shell`:

```text
id, nombre
1, "CLI-000001"
2, "CLI-000002"
3, "CLI-000003"
4, "CLI-000004"
```

## 1. Conteo inicial y primera carga (evidencia histórica)

Comando:

```bash
set -a; source .env >/dev/null 2>&1; set +a
docker compose -f "$PWD/docker-compose.yml" --project-directory "$PWD" exec -T pyspark python /home/jovyan/cargar_grafo.py --solo-conteos
docker compose -f "$PWD/docker-compose.yml" --project-directory "$PWD" exec -T pyspark python /home/jovyan/cargar_grafo.py
```

Salida real:

```text
NEO4J: conectado
CONTEOS NODOS: sin nodos
CONTEOS RELACIONES: sin relaciones
NEO4J: conectado
ANTES NODOS: sin nodos
ANTES RELACIONES: sin relaciones
CARGADO coaches: filas=1 lotes=1
CARGADO horarios: filas=3 lotes=1
CARGADO clientes: filas=4 lotes=1
CARGADO productos: filas=5 lotes=1
CARGADO asiste_a: filas=4 lotes=1
CARGADO impartida_por: filas=3 lotes=1
CARGADO consume: filas=20 lotes=1
DESPUES NODOS: Cliente=4, Coach=1, HorarioClase=3, Producto=5
DESPUES RELACIONES: ASISTE_A=4, CONSUME=20, IMPARTIDA_POR=3
```

## 2. Segunda carga consecutiva (evidencia histórica)

Comando:

```bash
set -a; source .env >/dev/null 2>&1; set +a
docker compose -f "$PWD/docker-compose.yml" --project-directory "$PWD" exec -T pyspark python /home/jovyan/cargar_grafo.py
```

Salida real:

```text
NEO4J: conectado
ANTES NODOS: Cliente=4, Coach=1, HorarioClase=3, Producto=5
ANTES RELACIONES: ASISTE_A=4, CONSUME=20, IMPARTIDA_POR=3
CARGADO coaches: filas=1 lotes=1
CARGADO horarios: filas=3 lotes=1
CARGADO clientes: filas=4 lotes=1
CARGADO productos: filas=5 lotes=1
CARGADO asiste_a: filas=4 lotes=1
CARGADO impartida_por: filas=3 lotes=1
CARGADO consume: filas=20 lotes=1
DESPUES NODOS: Cliente=4, Coach=1, HorarioClase=3, Producto=5
DESPUES RELACIONES: ASISTE_A=4, CONSUME=20, IMPARTIDA_POR=3
```

Resultado: `ANTES` y `DESPUES` de la segunda carga son idénticos para nodos y relaciones.

## 3. Ejecución y validación del archivo Cypher (evidencia histórica)

El archivo `neo4j/dubz_grafo.cypher` se envió por `stdin` al contenedor y cada sentencia se ejecutó con un lote vacío para comprobar sintaxis sin modificar el grafo.

Comando:

```bash
set -a; source .env >/dev/null 2>&1; set +a
docker compose -f "$PWD/docker-compose.yml" --project-directory "$PWD" exec -T pyspark python -c 'import os,sys; from neo4j import GraphDatabase; d=GraphDatabase.driver(os.environ["NEO4J_URI"],auth=(os.environ["NEO4J_USER"],os.environ["NEO4J_PASSWORD"])); st=[s.strip() for s in sys.stdin.read().split(";") if s.strip()]; print("SENTENCIAS CYpher:",len(st)); print("UNWIND+MERGE:",sum(1 for s in st if "UNWIND $batch" in s and "MERGE" in s));
with d.session(database=os.environ.get("NEO4J_DATABASE","neo4j")) as s:
    for q in st: s.execute_write(lambda tx,x=q: tx.run(x,batch=[]).consume())
    print("CYPHER ARCHIVO: ejecutado")
    print("PROPS NODO:", s.execute_read(lambda tx: tx.run("MATCH (n) RETURN DISTINCT keys(n) AS k ORDER BY k").data()))
    print("CLIENTE:", s.execute_read(lambda tx: tx.run("MATCH (c:Cliente {id_cliente: 3}) RETURN properties(c) AS p").data()))
    print("PRODUCTO:", s.execute_read(lambda tx: tx.run("MATCH (p:Producto {id_producto: 2}) RETURN properties(p) AS p").data()))
d.close()' < neo4j/dubz_grafo.cypher
```

Salida real:

```text
SENTENCIAS CYpher: 11
UNWIND+MERGE: 7
CYPHER ARCHIVO: ejecutado
PROPS NODO: [{'k': ['activo', 'id_producto', 'nombre', 'categoria', 'precio_unitario', 'stock_actual', 'total_consumos', 'unidades_consumidas', 'total_facturado']}, {'k': ['activo', 'nombre', 'total_asistencias', 'total_facturado', 'id_cliente', 'total_reservas', 'fecha_registro', 'total_consumos', 'unidades_consumidas']}, {'k': ['activo', 'titulo', 'fecha_sesion', 'hora_inicio', 'hora_fin', 'id_entrenamiento', 'dia_semana', 'cupo_maximo', 'id_clase_horario', 'id_coach', 'total_reservas', 'total_asistencias']}, {'k': ['nombre', 'stock_actual', 'id_producto', 'activo', 'categoria', 'precio_unitario', 'total_consumos', 'unidades_consumidas', 'total_facturado']}, {'k': ['nombre', 'total_asistencias', 'activo', 'total_facturado', 'id_cliente', 'total_reservas', 'fecha_registro', 'total_consumos', 'unidades_consumidas']}, {'k': ['titulo', 'fecha_sesion', 'hora_fin', 'cupo_maximo', 'activo', 'id_entrenamiento', 'dia_semana', 'hora_inicio', 'id_clase_horario', 'id_coach', 'total_reservas', 'total_asistencias']}, {'k': ['total_asistencias', 'rol', 'total_clases', 'total_reservas', 'id_coach', 'nombre', 'total_entrenamientos']}]
CLIENTE: [{'p': {'total_facturado': 1550025.0, 'unidades_consumidas': 50001, 'total_reservas': 1, 'id_cliente': 3, 'fecha_registro': '2026-10-16', 'total_consumos': 25001, 'total_asistencias': 1, 'nombre': 'Sofía Ramírez', 'activo': True}}]
PRODUCTO: [{'p': {'unidades_consumidas': 40002, 'total_facturado': 1280064.0, 'precio_unitario': 32.0, 'categoria': 'ELECTROLITOS', 'total_consumos': 20001, 'id_producto': 2, 'nombre': 'Electrolitos Sabor Mora 625ml', 'stock_actual': 37, 'activo': True}}]
```

## 4. Paridad script/archivo y ausencia de datos sensibles (evidencia histórica)

Comando:

```bash
set -a; source .env >/dev/null 2>&1; set +a
docker compose -f "$PWD/docker-compose.yml" --project-directory "$PWD" exec -T pyspark python -c 'import importlib.util,os,sys; from neo4j import GraphDatabase; spec=importlib.util.spec_from_file_location("cg","/home/jovyan/cargar_grafo.py"); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m); archivo=[s.strip() for s in sys.stdin.read().split(";") if s.strip()]; esperadas=list(m.CONSTRAINTS)+list(m.SENTENCIAS.values()); print("PARIDAD SCRIPT/CYPHER:", [s.replace(";","").strip() for s in archivo]==[s.strip() for s in esperadas]); print("CONTADORES CON +1 EN SCRIPT:", any(" + 1" in s for s in esperadas));
d=GraphDatabase.driver(os.environ["NEO4J_URI"],auth=(os.environ["NEO4J_USER"],os.environ["NEO4J_PASSWORD"]));
with d.session(database=os.environ.get("NEO4J_DATABASE","neo4j")) as s:
    claves=s.execute_read(lambda tx: tx.run("MATCH (n) UNWIND keys(n) AS k RETURN DISTINCT k ORDER BY k").data()); print("CLAVES CON telefono/email:", [x["k"] for x in claves if x["k"] in ("telefono","email","correo","phone")]);
    print("CLAVES:", ", ".join(x["k"] for x in claves));
d.close()' < neo4j/dubz_grafo.cypher
```

Salida real:

```text
PARIDAD SCRIPT/CYPHER: True
CONTADORES CON +1 EN SCRIPT: False
CLAVES CON telefono/email: []
CLAVES: activo, categoria, cupo_maximo, dia_semana, fecha_registro, fecha_sesion, hora_fin, hora_inicio, id_clase_horario, id_cliente, id_coach, id_entrenamiento, id_producto, nombre, precio_unitario, rol, stock_actual, titulo, total_asistencias, total_clases, total_consumos, total_entrenamientos, total_facturado, total_reservas, unidades_consumidas
```

## Notas

- En la evidencia histórica el Compose aún no montaba `neo4j/` dentro de `pyspark`; por eso el script llevaba sentencias embebidas y se comprobó paridad literal (`True`). El comando de paridad de la sección 4 ya no aplica: ahora el script importa directamente el archivo canónico.
- Los conteos del grafo se obtuvieron con Cypher (`MATCH (n)` / `MATCH ()-[r]->()`), no se estimaron.
- No se imprimieron valores de `.env`, contraseñas ni secretos.
- RESUELTO: la reproducción final repitió la doble carga y confirmó `nombre` con formato `CLI-000001` a `CLI-000004`, sin nombres reales.
