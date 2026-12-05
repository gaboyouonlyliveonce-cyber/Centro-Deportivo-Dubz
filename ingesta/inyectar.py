#!/usr/bin/env python3
import argparse
import csv
import hashlib
import json
import os
import re
import sys
from dataclasses import dataclass
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation
from pathlib import Path

import psycopg2
from psycopg2 import sql


BCRYPT_RE = re.compile(r"^\$2[aby]\$(1[2-9]|[2-9][0-9])\$[./A-Za-z0-9]{53}$")

UNIQUE_CHECKS = {
    "usuarios": [("username",), ("email",)],
    "clientes": [("id_usuario",)],
    "tipos_membresia": [("nombre_plan",)],
    "productos_recepcion": [("nombre",)],
    "entrenamientos": [("fecha_sesion",)],
    "bloques_entrenamiento": [("id_entrenamiento", "tipo_bloque"), ("id_entrenamiento", "orden_ejecucion")],
    "clases_horarios": [("id_entrenamiento", "dia_semana", "hora_inicio")],
    "historial_marcas_clientes": [("id_cliente", "fecha_medicion")],
    "reservas_asistencias": [("id_clase_horario", "id_cliente", "fecha_clase")],
}


@dataclass(frozen=True)
class TableSpec:
    name: str
    file_name: str
    pk: tuple
    columns: tuple
    sequence_column: str | None = None


TABLES = [
    TableSpec("usuarios", "usuarios.csv", ("id_usuario",), (
        "id_usuario", "username", "email", "password_hash", "rol", "activo", "creado_en",
    ), "id_usuario"),
    TableSpec("clientes", "clientes.csv", ("id_cliente",), (
        "id_cliente", "id_usuario", "nombre", "apellido", "telefono", "altura_cm", "peso_inicial_kg", "fecha_registro", "activo",
    ), "id_cliente"),
    TableSpec("tipos_membresia", "tipos_membresia.csv", ("id_tipo_membresia",), (
        "id_tipo_membresia", "nombre_plan", "duracion_dias", "precio", "descripcion",
    ), "id_tipo_membresia"),
    TableSpec("membresias_clientes", "membresias_clientes.csv", ("id_membresia",), (
        "id_membresia", "id_cliente", "id_tipo_membresia", "fecha_inicio", "fecha_fin", "estado", "recordatorio_enviado", "fecha_ultimo_recordatorio",
    ), "id_membresia"),
    TableSpec("productos_recepcion", "productos_recepcion.csv", ("id_producto",), (
        "id_producto", "nombre", "categoria", "precio_unitario", "stock_actual", "stock_minimo", "activo",
    ), "id_producto"),
    TableSpec("entrenamientos", "entrenamientos.csv", ("id_entrenamiento",), (
        "id_entrenamiento", "id_coach", "fecha_sesion", "titulo", "duracion_objetivo_min", "notas_coach", "creado_en",
    ), "id_entrenamiento"),
    TableSpec("bloques_entrenamiento", "bloques_entrenamiento.csv", ("id_bloque",), (
        "id_bloque", "id_entrenamiento", "tipo_bloque", "orden_ejecucion", "duracion_min", "descripcion_ejercicios", "equipamiento_requerido",
    ), "id_bloque"),
    TableSpec("clases_horarios", "clases_horarios.csv", ("id_clase_horario",), (
        "id_clase_horario", "id_entrenamiento", "dia_semana", "hora_inicio", "hora_fin", "cupo_maximo", "activo",
    ), "id_clase_horario"),
    TableSpec("historial_marcas_clientes", "historial_marcas_clientes.csv", ("id_registro",), (
        "id_registro", "id_cliente", "fecha_medicion", "peso_kg", "max_reps_situps", "max_reps_pushups", "max_reps_pullups", "observaciones",
    ), "id_registro"),
    TableSpec("consumos_pendientes", "consumos_pendientes.csv", ("id_consumo",), (
        "id_consumo", "id_cliente", "id_producto", "cantidad", "precio_unitario_congelado", "estado_pago", "fecha_consumo", "fecha_pago",
    ), "id_consumo"),
    TableSpec("reservas_asistencias", "reservas_asistencias.csv", ("id_reserva",), (
        "id_reserva", "id_clase_horario", "id_cliente", "fecha_clase", "estado_asistencia", "fecha_registro",
    ), "id_reserva"),
]


class IngestError(RuntimeError):
    pass


def load_env_file(env_path: Path) -> None:
    if not env_path.exists():
        return
    for raw in env_path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        os.environ.setdefault(key, value)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(8192), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_bool(value: str, ctx: str) -> str:
    v = value.strip().lower()
    if v in {"true", "t", "1", "yes", "y"}:
        return "true"
    if v in {"false", "f", "0", "no", "n"}:
        return "false"
    raise IngestError(f"Valor booleano inválido en {ctx}: {value!r}")


def normalize_value(table: str, column: str, value: str | None) -> str | None:
    if value is None:
        return None
    v = value.strip()
    if v == "":
        return None
    if table == "usuarios" and column == "password_hash":
        if not BCRYPT_RE.match(v):
            raise IngestError("usuarios.password_hash no cumple formato bcrypt PostgreSQL ($2a$/$2b$/$2y$) con costo >= 12")
        return v
    if column in {"activo", "recordatorio_enviado"}:
        return parse_bool(v, f"{table}.{column}")
    return v


def read_csv(spec: TableSpec, path: Path) -> list[dict]:
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames is None:
            raise IngestError(f"{path.name}: CSV sin encabezado")
        fields = [h.strip() for h in reader.fieldnames]
        expected = list(spec.columns)
        missing = [c for c in expected if c not in fields]
        extra = [c for c in fields if c not in expected]
        if missing or extra:
            raise IngestError(f"{path.name}: encabezado inválido; faltan={missing} extra={extra} esperado={expected}")
        rows = []
        for i, row in enumerate(reader, start=2):
            if all((row.get(c) is None or str(row.get(c)).strip() == "") for c in fields):
                continue
            normalized = {}
            for c in spec.columns:
                normalized[c] = normalize_value(spec.name, c, row.get(c))
            rows.append({"_line": i, **normalized})
        return rows


def db_connect(args):
    return psycopg2.connect(
        host=args.host,
        port=args.port,
        dbname=args.dbname,
        user=args.user,
        password=args.password,
        sslmode=args.sslmode,
    )


def fetch_existing(cur, spec: TableSpec, pk_values: list[tuple]):
    if not pk_values:
        return {}
    cols = list(spec.columns)
    key_cols = list(spec.pk)
    query = sql.SQL("SELECT {cols} FROM {table} WHERE ({keys}) IN ({values})").format(
        cols=sql.SQL(",").join(map(sql.Identifier, cols)),
        table=sql.Identifier(spec.name),
        keys=sql.SQL(",").join(map(sql.Identifier, key_cols)),
        values=sql.SQL(",").join(
            sql.SQL("({})").format(sql.SQL(",").join(sql.Placeholder() * len(key_cols))) for _ in pk_values
        ),
    )
    params = [v for pk in pk_values for v in pk]
    cur.execute(query, params)
    result = {}
    for rec in cur.fetchall():
        row = dict(zip(cols, rec))
        key = tuple(str(row[k]) if row[k] is not None else None for k in key_cols)
        result[key] = row
    return result


def canonicalize_db_value(value):
    if value is None:
        return None
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, Decimal):
        return format(value.normalize(), 'f') if value == value.to_integral() else format(value, 'f')
    if isinstance(value, datetime):
        if value.tzinfo is None:
            return value.strftime("%Y-%m-%d %H:%M:%S")
        return value.astimezone(timezone.utc).isoformat()
    if hasattr(value, "isoformat"):
        if hasattr(value, "hour") and not hasattr(value, "year"):
            return value.strftime("%H:%M:%S")
        try:
            return value.isoformat()
        except Exception:
            return str(value)
    return str(value)


def canonicalize_csv_value(value, column=None):
    if value is None:
        return None
    v = str(value).strip()
    if column in {"hora_inicio", "hora_fin"} and re.match(r"^\d{2}:\d{2}$", v):
        return v + ":00"
    if column in {"fecha_consumo", "fecha_pago", "fecha_ultimo_recordatorio", "creado_en", "fecha_registro_ts"} and re.match(r"^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$", v):
        return v + ":00"
    return v


def compare_rows(spec: TableSpec, csv_row: dict, db_row: dict):
    diffs = []
    for col in spec.columns:
        cval = canonicalize_csv_value(csv_row.get(col), col)
        dval = canonicalize_db_value(db_row.get(col))
        if cval is not None and dval is not None:
            try:
                if col not in {"password_hash"}:
                    cd = Decimal(cval)
                    dd = Decimal(dval)
                    if cd == dd:
                        continue
            except (InvalidOperation, ValueError):
                pass
            if "fecha" in col or col in {"creado_en", "fecha_ultimo_recordatorio", "fecha_consumo", "fecha_pago", "hora_inicio", "hora_fin"}:
                cv = cval.replace("T", " ")
                dv = dval.replace("T", " ")
                if len(cv) == 16:
                    cv = cv + ":00"
                if len(dv) == 16:
                    dv = dv + ":00"
                if cv[:19] == dv[:19] or cv == dv:
                    continue
        if cval != dval:
            # date-only columns
            if cval is not None and dval is not None and col in {"fecha_registro","fecha_inicio","fecha_fin","fecha_sesion","fecha_medicion","fecha_clase"}:
                if cval[:10] == dval[:10]:
                    continue
            diffs.append(col)
    return diffs


def ensure_no_conflicting_uniques(cur, spec: TableSpec, rows: list[dict]):
    checks = UNIQUE_CHECKS.get(spec.name, [])
    for row in rows:
        for cols in checks:
            vals = [row.get(c) for c in cols]
            if any(v is None for v in vals):
                continue
            where = sql.SQL(" AND ").join(
                sql.SQL("{} = {}").format(sql.Identifier(c), sql.Placeholder()) if v is not None else sql.SQL("{} IS NULL").format(sql.Identifier(c))
                for c, v in zip(cols, vals)
            )
            params = [v for v in vals if v is not None]
            pk_where = sql.SQL(" AND ").join(sql.SQL("{} = {}").format(sql.Identifier(pk), sql.Placeholder()) for pk in spec.pk)
            pk_params = [row[pk] for pk in spec.pk]
            q = sql.SQL("SELECT {pk} FROM {table} WHERE {where} AND NOT ({pk_where}) LIMIT 1").format(
                pk=sql.SQL(",").join(map(sql.Identifier, spec.pk)),
                table=sql.Identifier(spec.name),
                where=where,
                pk_where=pk_where,
            )
            cur.execute(q, params + pk_params)
            found = cur.fetchone()
            if found:
                raise IngestError(
                    f"{spec.file_name}: conflicto de unicidad en {cols} con fila existente PK={found} para CSV línea {row['_line']}"
                )


def validate_business_rules(spec: TableSpec, rows: list[dict]):
    vistos = {}
    for row in rows:
        for cols in UNIQUE_CHECKS.get(spec.name, []):
            valores = tuple(row.get(c) for c in cols)
            if any(v is None for v in valores):
                continue
            clave = (cols, valores)
            if clave in vistos:
                raise IngestError(
                    f"{spec.file_name}: duplicado interno en {cols} entre líneas {vistos[clave]} y {row['_line']}"
                )
            vistos[clave] = row["_line"]
    if spec.name == "entrenamientos":
        for r in rows:
            if str(r.get("duracion_objetivo_min")) != "60":
                raise IngestError(f"entrenamientos línea {r['_line']}: duracion_objetivo_min debe ser 60")
    if spec.name == "bloques_entrenamiento":
        by_ent = {}
        for r in rows:
            try:
                dur = int(r["duracion_min"])
            except Exception:
                raise IngestError(f"bloques_entrenamiento línea {r['_line']}: duracion_min inválida")
            if not (1 <= dur <= 59):
                raise IngestError(f"bloques_entrenamiento línea {r['_line']}: duracion_min debe estar entre 1 y 59")
            by_ent.setdefault(r["id_entrenamiento"], []).append(dur)
        for ent, durs in by_ent.items():
            if sum(durs) > 60:
                raise IngestError(f"bloques_entrenamiento: suma de duracion_min excede 60 para id_entrenamiento={ent}")


def copy_to_temp(cur, spec: TableSpec, rows: list[dict]):
    tmp = f"tmp_ingesta_{spec.name}"
    cols = list(spec.columns)
    cur.execute(sql.SQL("DROP TABLE IF EXISTS pg_temp.{tmp}").format(tmp=sql.Identifier(tmp)))
    col_defs = sql.SQL(",").join(sql.SQL("{} TEXT").format(sql.Identifier(c)) for c in cols)
    cur.execute(sql.SQL("CREATE TEMP TABLE {tmp} ({defs}) ON COMMIT DROP").format(tmp=sql.Identifier(tmp), defs=col_defs))
    if not rows:
        return tmp
    import io
    buf = io.StringIO()
    writer = csv.writer(buf, quoting=csv.QUOTE_MINIMAL)
    for r in rows:
        writer.writerow([r.get(c) if r.get(c) is not None else "" for c in cols])
    buf.seek(0)
    copy_sql = sql.SQL("COPY {tmp} ({cols}) FROM STDIN WITH (FORMAT CSV)").format(
        tmp=sql.Identifier(tmp), cols=sql.SQL(",").join(map(sql.Identifier, cols))
    )
    cur.copy_expert(copy_sql.as_string(cur.connection), buf)
    return tmp


def cast_expr(col: str):
    casts = {
        "activo": "boolean", "recordatorio_enviado": "boolean",
        "fecha_registro": "date", "fecha_inicio": "date", "fecha_fin": "date", "fecha_sesion": "date",
        "fecha_medicion": "date", "fecha_clase": "date",
        "creado_en": "timestamp", "fecha_ultimo_recordatorio": "timestamp", "fecha_consumo": "timestamp",
        "fecha_pago": "timestamp", "fecha_registro_ts": "timestamp",
        "hora_inicio": "time", "hora_fin": "time",
        "altura_cm": "numeric", "peso_inicial_kg": "numeric", "peso_kg": "numeric", "precio": "numeric",
        "precio_unitario": "numeric", "precio_unitario_congelado": "numeric",
    }
    # integer-like
    int_cols = {"id_usuario","id_cliente","id_tipo_membresia","id_membresia","id_producto","id_entrenamiento","id_bloque","id_clase_horario","id_registro","id_consumo","id_reserva","duracion_dias","stock_actual","stock_minimo","duracion_objetivo_min","orden_ejecucion","duracion_min","cupo_maximo","cantidad","max_reps_situps","max_reps_pushups","max_reps_pullups"}
    if col in casts:
        return sql.SQL("NULLIF({c}, '')::{cast}").format(c=sql.Identifier(col), cast=sql.SQL(casts[col]))
    if col in int_cols:
        return sql.SQL("NULLIF({c}, '')::integer").format(c=sql.Identifier(col))
    if col == "orden_ejecucion":
        return sql.SQL("NULLIF({c}, '')::smallint").format(c=sql.Identifier(col))
    return sql.SQL("NULLIF({c}, '')").format(c=sql.Identifier(col))


def insert_from_temp(cur, spec: TableSpec, tmp: str, rows: list[dict]):
    if not rows:
        return 0
    cols = list(spec.columns)
    select_exprs = []
    for c in cols:
        if c in {"activo", "recordatorio_enviado"}:
            select_exprs.append(sql.SQL("NULLIF({c}, '')::boolean").format(c=sql.Identifier(c)))
        elif c in {"fecha_registro","fecha_inicio","fecha_fin","fecha_sesion","fecha_medicion","fecha_clase"}:
            select_exprs.append(sql.SQL("NULLIF({c}, '')::date").format(c=sql.Identifier(c)))
        elif c in {"creado_en","fecha_ultimo_recordatorio","fecha_consumo","fecha_pago","fecha_registro"} and spec.name != "clientes":
            select_exprs.append(sql.SQL("NULLIF({c}, '')::timestamp").format(c=sql.Identifier(c)))
        elif c == "fecha_registro" and spec.name == "clientes":
            select_exprs.append(sql.SQL("NULLIF({c}, '')::date").format(c=sql.Identifier(c)))
        elif c in {"hora_inicio","hora_fin"}:
            select_exprs.append(sql.SQL("NULLIF({c}, '')::time").format(c=sql.Identifier(c)))
        elif c in {"altura_cm","peso_inicial_kg","peso_kg","precio","precio_unitario","precio_unitario_congelado"}:
            select_exprs.append(sql.SQL("NULLIF({c}, '')::numeric").format(c=sql.Identifier(c)))
        elif c == "orden_ejecucion":
            select_exprs.append(sql.SQL("NULLIF({c}, '')::smallint").format(c=sql.Identifier(c)))
        elif c.startswith("id_") or c in {"duracion_dias","stock_actual","stock_minimo","duracion_objetivo_min","duracion_min","cupo_maximo","cantidad","max_reps_situps","max_reps_pushups","max_reps_pullups"}:
            select_exprs.append(sql.SQL("NULLIF({c}, '')::integer").format(c=sql.Identifier(c)))
        else:
            select_exprs.append(sql.SQL("NULLIF({c}, '')").format(c=sql.Identifier(c)))

    q = sql.SQL("INSERT INTO {table} ({cols}) SELECT {exprs} FROM {tmp}").format(
        table=sql.Identifier(spec.name),
        cols=sql.SQL(",").join(map(sql.Identifier, cols)),
        exprs=sql.SQL(",").join(select_exprs),
        tmp=sql.Identifier(tmp),
    )
    cur.execute(q)
    return cur.rowcount


def adjust_sequences(cur):
    adjusted = []
    for spec in TABLES:
        if not spec.sequence_column:
            continue
        cur.execute(sql.SQL("SELECT pg_get_serial_sequence(%s, %s)"), (f"public.{spec.name}", spec.sequence_column))
        seq = cur.fetchone()[0]
        if not seq:
            continue
        q = sql.SQL("SELECT setval(%s, GREATEST((SELECT COALESCE(MAX({col}), 1) FROM {table}), 1), (SELECT COALESCE(MAX({col}),0) > 0 FROM {table}))").format(
            col=sql.Identifier(spec.sequence_column), table=sql.Identifier(spec.name)
        )
        cur.execute(q, (seq,))
        adjusted.append(seq)
    return adjusted


def analyze_tables(cur):
    for spec in TABLES:
        cur.execute(sql.SQL("ANALYZE {}").format(sql.Identifier(spec.name)))


def build_report(spec_results, simular, dbname, started_at, ended_at, files_meta):
    total_read = sum(r["read"] for r in spec_results)
    total_inserted = sum(r["inserted"] for r in spec_results)
    total_rejected = sum(r["rejected"] for r in spec_results)
    return {
        "fecha_inicio_utc": started_at.isoformat(),
        "fecha_fin_utc": ended_at.isoformat(),
        "base_datos": dbname,
        "simular": simular,
        "total_leidas": total_read,
        "total_insertadas": total_inserted,
        "total_rechazadas": total_rejected,
        "archivos": files_meta,
        "tablas": spec_results,
    }


def write_bitacora(report, bitacora_dir: Path):
    bitacora_dir.mkdir(parents=True, exist_ok=True)
    ahora = datetime.now(timezone.utc)
    ts = ahora.strftime("%Y%m%dT%H%M%S%fZ")
    path = bitacora_dir / f"carga_{ts}_pid{os.getpid()}.json"
    path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    return path


def construir_parser():
    parser = argparse.ArgumentParser(description="Ingesta transaccional DuBz")
    parser.add_argument("--input-dir", default=None)
    parser.add_argument("--env-file", default=str(Path(__file__).resolve().parents[1] / ".env"))
    parser.add_argument("--host", default=None)
    parser.add_argument("--port", default=None)
    parser.add_argument("--dbname", default=None)
    parser.add_argument("--user", default=None)
    parser.add_argument("--password", default=None)
    parser.add_argument("--sslmode", default=None)
    parser.add_argument("--simular", action="store_true")
    parser.add_argument("--bitacora-dir", default=str(Path(__file__).resolve().parent / "bitacora"))
    parser.add_argument(
        "--permitir-trigger-consumos",
        action="store_true",
        help="Permite que el trigger de consumos permanezca activo durante la carga histórica",
    )
    return parser


def argumentos_seguros(args):
    return {clave: valor for clave, valor in vars(args).items() if clave != "password"}


def sanitizar_error(error, args):
    texto = str(error)
    if args.password:
        texto = texto.replace(args.password, "***")
    return texto


def main():
    parser = construir_parser()
    preliminares, _ = parser.parse_known_args()
    load_env_file(Path(preliminares.env_file))
    args = parser.parse_args()
    args.input_dir = args.input_dir or str(Path(__file__).resolve().parent / "ejemplos")
    args.host = args.host or os.environ.get("POSTGRES_HOST", "localhost")
    args.port = args.port or os.environ.get("POSTGRES_PORT", "5432")
    args.dbname = args.dbname or os.environ.get("POSTGRES_DB", "centro_deportivo")
    args.user = args.user or os.environ.get("POSTGRES_USER", "postgres")
    args.password = args.password or os.environ.get("POSTGRES_PASSWORD")
    args.sslmode = args.sslmode or os.environ.get("POSTGRES_SSLMODE", "prefer")
    if not args.password:
        print("ERROR: falta contraseña (POSTGRES_PASSWORD o --password)", file=sys.stderr)
        sys.exit(2)

    input_dir = Path(args.input_dir).resolve()
    if not input_dir.exists():
        print(f"ERROR: no existe input-dir {input_dir}", file=sys.stderr)
        sys.exit(2)

    started_at = datetime.now(timezone.utc)
    spec_results = []
    files_meta = []
    conn = None
    try:
        conn = db_connect(args)
        conn.autocommit = False
        with conn.cursor() as cur:
            cur.execute("SET LOCAL statement_timeout = '120s'")
            desactivar_trigger = not args.permitir_trigger_consumos
            if desactivar_trigger:
                cur.execute("ALTER TABLE consumos_pendientes DISABLE TRIGGER trg_antes_insertar_consumo")
            try:
                for spec in TABLES:
                    path = input_dir / spec.file_name
                    if not path.exists():
                        spec_results.append({"tabla": spec.name, "archivo": spec.file_name, "read": 0, "inserted": 0, "rejected": 0, "status": "omitido_no_existe"})
                        continue
                    rows = read_csv(spec, path)
                    file_hash = sha256_file(path)
                    files_meta.append({"tabla": spec.name, "archivo": str(path.name), "sha256": file_hash, "leidas": len(rows)})
                    validate_business_rules(spec, rows)
                    ensure_no_conflicting_uniques(cur, spec, rows)
                    pk_values = [tuple(r[pk] for pk in spec.pk) for r in rows]
                    existing = fetch_existing(cur, spec, pk_values)
                    to_insert = []
                    rejected = 0
                    for r in rows:
                        key = tuple(str(r[pk]) if r.get(pk) is not None else None for pk in spec.pk)
                        if key in existing:
                            diffs = compare_rows(spec, r, existing[key])
                            if diffs:
                                raise IngestError(
                                    f"{spec.file_name} línea {r['_line']}: llave existente {spec.pk}={key} con contenido distinto en columnas {diffs}"
                                )
                            rejected += 1
                            continue
                        to_insert.append(r)
                    tmp = copy_to_temp(cur, spec, to_insert)
                    inserted = insert_from_temp(cur, spec, tmp, to_insert)
                    spec_results.append({
                        "tabla": spec.name, "archivo": spec.file_name, "read": len(rows),
                        "inserted": inserted, "rejected": rejected, "status": "ok"
                    })
            finally:
                if desactivar_trigger:
                    cur.execute("ALTER TABLE consumos_pendientes ENABLE TRIGGER trg_antes_insertar_consumo")

            adjusted = adjust_sequences(cur)
            analyze_tables(cur)
            if args.simular:
                conn.rollback()
                status = "SIMULACION_ROLLBACK"
            else:
                conn.commit()
                status = "COMMIT"
        ended_at = datetime.now(timezone.utc)
        report = build_report(spec_results, args.simular, args.dbname, started_at, ended_at, files_meta)
        report["estado"] = status
        report["argumentos"] = argumentos_seguros(args)
        report["trigger_consumos"] = "activo" if args.permitir_trigger_consumos else "desactivado_durante_carga"
        report["secuencias_ajustadas"] = adjusted
        report["post_carga"] = {
            "analyze": "ejecutado en tablas de ingesta",
            "recarga_grafo_documentada": "docker compose exec -T jupyter python /home/jovyan/cargar_grafo.py",
            "recarga_etl_documentada": "docker compose exec -T pyspark python /app/etl/run.py"
        }
        bit_path = write_bitacora(report, Path(args.bitacora_dir))
        print(json.dumps({"resultado": status, "bitacora": str(bit_path), "resumen": report["tablas"], "totales": {
            "leidas": report["total_leidas"], "insertadas": report["total_insertadas"], "rechazadas": report["total_rechazadas"]
        }}, ensure_ascii=False, indent=2))
    except Exception as e:
        ended_at = datetime.now(timezone.utc)
        if conn is not None:
            try:
                conn.rollback()
            except Exception:
                pass
        mensaje = sanitizar_error(e, args)
        err_report = build_report(spec_results, args.simular, args.dbname, started_at, ended_at, files_meta)
        err_report["estado"] = "ERROR_ROLLBACK"
        err_report["argumentos"] = argumentos_seguros(args)
        err_report["error"] = mensaje
        try:
            bit_path = write_bitacora(err_report, Path(args.bitacora_dir))
        except Exception:
            bit_path = None
        print(json.dumps({"resultado": "ERROR_ROLLBACK", "error": mensaje, "bitacora": str(bit_path) if bit_path else None, "resumen": spec_results}, ensure_ascii=False, indent=2), file=sys.stderr)
        sys.exit(1)
    finally:
        if conn is not None:
            try:
                conn.close()
            except Exception:
                pass


if __name__ == "__main__":
    main()
