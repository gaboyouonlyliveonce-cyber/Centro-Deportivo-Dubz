import argparse
import os
from datetime import date, time
from decimal import Decimal
from pathlib import Path

import psycopg2
from neo4j import GraphDatabase
from psycopg2.extras import RealDictCursor


CLAVES_CYPHER = (
    "clientes",
    "horarios",
    "coaches",
    "productos",
    "asiste_a",
    "impartida_por",
    "consume",
)


def ruta_cypher() -> Path:
    candidatas = (
        Path(os.environ.get("CYPHER_PATH", "/app/neo4j/dubz_grafo.cypher")),
        Path(__file__).resolve().parents[1] / "neo4j" / "dubz_grafo.cypher",
    )
    for candidata in candidatas:
        if candidata.exists():
            return candidata
    raise FileNotFoundError("No se encontró neo4j/dubz_grafo.cypher")


def cargar_sentencias():
    texto = ruta_cypher().read_text(encoding="utf-8")
    partes = [parte.strip() for parte in texto.split(";") if parte.strip()]
    constraints = tuple(parte for parte in partes if parte.startswith("CREATE CONSTRAINT"))
    sentencias = [parte for parte in partes if not parte.startswith("CREATE CONSTRAINT")]
    if len(constraints) != 4 or len(sentencias) != len(CLAVES_CYPHER):
        raise ValueError("El archivo Cypher no tiene 4 constraints y 7 sentencias")
    return constraints, dict(zip(CLAVES_CYPHER, sentencias))


TMP_RESERVAS = """
CREATE TEMP TABLE tmp_reservas_por_clase_cliente ON COMMIT DROP AS
SELECT id_clase_horario,
       id_cliente,
       count(*)::int AS total_reservas,
       count(*) FILTER (WHERE estado_asistencia = 'ASISTIO')::int AS total_asistencias,
       max(fecha_clase)::text AS ultima_fecha_clase
FROM reservas_asistencias
GROUP BY id_clase_horario, id_cliente
"""

TMP_CONSUMOS = """
CREATE TEMP TABLE tmp_consumos_por_cliente_producto ON COMMIT DROP AS
SELECT id_cliente,
       id_producto,
       count(*)::int AS total_consumos,
       sum(cantidad)::int AS unidades_consumidas,
       sum(subtotal)::numeric(14,2) AS total_facturado
FROM consumos_pendientes
GROUP BY id_cliente, id_producto
"""

CONSULTAS = {
    "clientes": """
SELECT c.id_cliente,
       'CLI-' || lpad(c.id_cliente::text, 6, '0') AS nombre,
       c.fecha_registro::text AS fecha_registro,
       c.activo,
       coalesce(r.total_reservas, 0) AS total_reservas,
       coalesce(r.total_asistencias, 0) AS total_asistencias,
       coalesce(k.total_consumos, 0) AS total_consumos,
       coalesce(k.unidades_consumidas, 0) AS unidades_consumidas,
       coalesce(k.total_facturado, 0)::float AS total_facturado
FROM clientes c
LEFT JOIN (
    SELECT id_cliente,
           sum(total_reservas)::int AS total_reservas,
           sum(total_asistencias)::int AS total_asistencias
    FROM tmp_reservas_por_clase_cliente
    GROUP BY id_cliente
) r ON r.id_cliente = c.id_cliente
LEFT JOIN (
    SELECT id_cliente,
           sum(total_consumos)::int AS total_consumos,
           sum(unidades_consumidas)::int AS unidades_consumidas,
           sum(total_facturado)::float AS total_facturado
    FROM tmp_consumos_por_cliente_producto
    GROUP BY id_cliente
) k ON k.id_cliente = c.id_cliente
ORDER BY c.id_cliente
""",
    "horarios": """
SELECT ch.id_clase_horario,
       ch.id_entrenamiento,
       e.id_coach,
       ch.dia_semana,
       ch.hora_inicio::text AS hora_inicio,
       ch.hora_fin::text AS hora_fin,
       ch.cupo_maximo,
       ch.activo,
       e.titulo,
       e.fecha_sesion::text AS fecha_sesion,
       coalesce(r.total_reservas, 0) AS total_reservas,
       coalesce(r.total_asistencias, 0) AS total_asistencias
FROM clases_horarios ch
JOIN entrenamientos e ON e.id_entrenamiento = ch.id_entrenamiento
LEFT JOIN (
    SELECT id_clase_horario,
           sum(total_reservas)::int AS total_reservas,
           sum(total_asistencias)::int AS total_asistencias
    FROM tmp_reservas_por_clase_cliente
    GROUP BY id_clase_horario
) r ON r.id_clase_horario = ch.id_clase_horario
ORDER BY ch.id_clase_horario
""",
    "coaches": """
SELECT u.id_usuario AS id_coach,
       u.username AS nombre,
       u.rol,
       coalesce(c.total_entrenamientos, 0) AS total_entrenamientos,
       coalesce(c.total_clases, 0) AS total_clases,
       coalesce(c.total_reservas, 0) AS total_reservas,
       coalesce(c.total_asistencias, 0) AS total_asistencias
FROM usuarios u
LEFT JOIN (
    SELECT e.id_coach,
           count(DISTINCT e.id_entrenamiento)::int AS total_entrenamientos,
           count(DISTINCT ch.id_clase_horario)::int AS total_clases,
           coalesce(sum(r.total_reservas), 0)::int AS total_reservas,
           coalesce(sum(r.total_asistencias), 0)::int AS total_asistencias
    FROM entrenamientos e
    LEFT JOIN clases_horarios ch ON ch.id_entrenamiento = e.id_entrenamiento
    LEFT JOIN tmp_reservas_por_clase_cliente r ON r.id_clase_horario = ch.id_clase_horario
    GROUP BY e.id_coach
) c ON c.id_coach = u.id_usuario
WHERE u.rol IN ('COACH', 'HEAD_COACH')
ORDER BY u.id_usuario
""",
    "productos": """
SELECT p.id_producto,
       p.nombre,
       p.categoria,
       p.precio_unitario::float AS precio_unitario,
       p.stock_actual,
       p.activo,
       coalesce(k.total_consumos, 0) AS total_consumos,
       coalesce(k.unidades_consumidas, 0) AS unidades_consumidas,
       coalesce(k.total_facturado, 0)::float AS total_facturado
FROM productos_recepcion p
LEFT JOIN (
    SELECT id_producto,
           sum(total_consumos)::int AS total_consumos,
           sum(unidades_consumidas)::int AS unidades_consumidas,
           sum(total_facturado)::float AS total_facturado
    FROM tmp_consumos_por_cliente_producto
    GROUP BY id_producto
) k ON k.id_producto = p.id_producto
ORDER BY p.id_producto
""",
    "asiste_a": """
SELECT id_cliente,
       id_clase_horario,
       total_reservas,
       total_asistencias,
       ultima_fecha_clase
FROM tmp_reservas_por_clase_cliente
ORDER BY id_clase_horario, id_cliente
""",
    "impartida_por": """
SELECT DISTINCT ch.id_clase_horario,
       ch.id_entrenamiento,
       e.id_coach
FROM clases_horarios ch
JOIN entrenamientos e ON e.id_entrenamiento = ch.id_entrenamiento
ORDER BY ch.id_clase_horario
""",
    "consume": """
SELECT id_cliente,
       id_producto,
       total_consumos,
       unidades_consumidas,
       total_facturado::float AS total_facturado
FROM tmp_consumos_por_cliente_producto
ORDER BY id_cliente, id_producto
""",
}

ORDEN = (
    "coaches",
    "horarios",
    "clientes",
    "productos",
    "asiste_a",
    "impartida_por",
    "consume",
)

NEO4J_DB = os.environ.get("NEO4J_DATABASE", "neo4j")


def normalizar(valor):
    if isinstance(valor, Decimal):
        return float(valor)
    if isinstance(valor, (date, time)):
        return valor.isoformat()
    return valor


def filas_de(cur, sql):
    cur.execute(sql)
    return [{clave: normalizar(valor) for clave, valor in dict(fila).items()} for fila in cur.fetchall()]


def lotes_de(filas, tamano):
    for inicio in range(0, len(filas), tamano):
        yield filas[inicio:inicio + tamano]


def crear_constraints(driver, constraints):
    with driver.session(database=NEO4J_DB) as sesion:
        for sentencia in constraints:
            sesion.execute_write(lambda tx, q=sentencia: tx.run(q).consume())


def cargar(driver, clave, filas, tamano, sentencias):
    sentencia = sentencias[clave]
    total_lotes = 0
    with driver.session(database=NEO4J_DB) as sesion:
        for lote in lotes_de(filas, tamano):
            sesion.execute_write(lambda tx, q=sentencia, b=lote: tx.run(q, batch=b).consume())
            total_lotes += 1
    return total_lotes


def conteos(driver):
    with driver.session(database=NEO4J_DB) as sesion:
        nodos = sesion.execute_read(
            lambda tx: tx.run(
                "MATCH (n) RETURN labels(n)[0] AS etiqueta, count(*) AS total ORDER BY etiqueta"
            ).data()
        )
        relaciones = sesion.execute_read(
            lambda tx: tx.run(
                "MATCH ()-[r]->() RETURN type(r) AS tipo, count(*) AS total ORDER BY tipo"
            ).data()
        )
    return nodos, relaciones


def imprimir_conteos(etiqueta, nodos, relaciones):
    texto_nodos = ", ".join(f"{f['etiqueta']}={f['total']}" for f in nodos) or "sin nodos"
    texto_rels = ", ".join(f"{f['tipo']}={f['total']}" for f in relaciones) or "sin relaciones"
    print(f"{etiqueta} NODOS: {texto_nodos}")
    print(f"{etiqueta} RELACIONES: {texto_rels}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--solo-conteos", action="store_true")
    parser.add_argument("--batch-size", type=int, default=500)
    args = parser.parse_args()

    driver = GraphDatabase.driver(
        os.environ["NEO4J_URI"],
        auth=(os.environ["NEO4J_USER"], os.environ["NEO4J_PASSWORD"]),
    )
    try:
        driver.verify_connectivity()
        print("NEO4J: conectado")
        if args.solo_conteos:
            imprimir_conteos("CONTEOS", *conteos(driver))
            return

        imprimir_conteos("ANTES", *conteos(driver))
        constraints, sentencias = cargar_sentencias()
        with psycopg2.connect(
            host=os.environ["POSTGRES_HOST"],
            port=int(os.environ["POSTGRES_PORT"]),
            user=os.environ["POSTGRES_USER"],
            password=os.environ["POSTGRES_PASSWORD"],
            dbname=os.environ["POSTGRES_DB"],
        ) as conexion:
            with conexion.cursor(cursor_factory=RealDictCursor) as cur:
                cur.execute(TMP_RESERVAS)
                cur.execute(TMP_CONSUMOS)
                datos = {clave: filas_de(cur, sql) for clave, sql in CONSULTAS.items()}

        crear_constraints(driver, constraints)
        for clave in ORDEN:
            total_lotes = cargar(driver, clave, datos[clave], args.batch_size, sentencias)
            print(f"CARGADO {clave}: filas={len(datos[clave])} lotes={total_lotes}")

        imprimir_conteos("DESPUES", *conteos(driver))
    finally:
        driver.close()


if __name__ == "__main__":
    main()
