CREATE CONSTRAINT cliente_id IF NOT EXISTS FOR (c:Cliente) REQUIRE c.id_cliente IS UNIQUE;

CREATE CONSTRAINT horario_clase_id IF NOT EXISTS FOR (h:HorarioClase) REQUIRE h.id_clase_horario IS UNIQUE;

CREATE CONSTRAINT coach_id IF NOT EXISTS FOR (o:Coach) REQUIRE o.id_coach IS UNIQUE;

CREATE CONSTRAINT producto_id IF NOT EXISTS FOR (p:Producto) REQUIRE p.id_producto IS UNIQUE;

UNWIND $batch AS row
MERGE (c:Cliente {id_cliente: row.id_cliente})
  ON CREATE SET c.nombre = row.nombre,
                c.fecha_registro = row.fecha_registro,
                c.activo = row.activo,
                c.total_reservas = row.total_reservas,
                c.total_asistencias = row.total_asistencias,
                c.total_consumos = row.total_consumos,
                c.unidades_consumidas = row.unidades_consumidas,
                c.total_facturado = row.total_facturado
  ON MATCH SET c.nombre = row.nombre,
               c.fecha_registro = row.fecha_registro,
               c.activo = row.activo,
               c.total_reservas = row.total_reservas,
               c.total_asistencias = row.total_asistencias,
               c.total_consumos = row.total_consumos,
               c.unidades_consumidas = row.unidades_consumidas,
               c.total_facturado = row.total_facturado;

UNWIND $batch AS row
MERGE (h:HorarioClase {id_clase_horario: row.id_clase_horario})
  ON CREATE SET h.id_entrenamiento = row.id_entrenamiento,
                h.id_coach = row.id_coach,
                h.dia_semana = row.dia_semana,
                h.hora_inicio = row.hora_inicio,
                h.hora_fin = row.hora_fin,
                h.cupo_maximo = row.cupo_maximo,
                h.activo = row.activo,
                h.titulo = row.titulo,
                h.fecha_sesion = row.fecha_sesion,
                h.total_reservas = row.total_reservas,
                h.total_asistencias = row.total_asistencias
  ON MATCH SET h.id_entrenamiento = row.id_entrenamiento,
               h.id_coach = row.id_coach,
               h.dia_semana = row.dia_semana,
               h.hora_inicio = row.hora_inicio,
               h.hora_fin = row.hora_fin,
               h.cupo_maximo = row.cupo_maximo,
               h.activo = row.activo,
               h.titulo = row.titulo,
               h.fecha_sesion = row.fecha_sesion,
               h.total_reservas = row.total_reservas,
               h.total_asistencias = row.total_asistencias;

UNWIND $batch AS row
MERGE (o:Coach {id_coach: row.id_coach})
  ON CREATE SET o.nombre = row.nombre,
                o.rol = row.rol,
                o.total_entrenamientos = row.total_entrenamientos,
                o.total_clases = row.total_clases,
                o.total_reservas = row.total_reservas,
                o.total_asistencias = row.total_asistencias
  ON MATCH SET o.nombre = row.nombre,
               o.rol = row.rol,
               o.total_entrenamientos = row.total_entrenamientos,
               o.total_clases = row.total_clases,
               o.total_reservas = row.total_reservas,
               o.total_asistencias = row.total_asistencias;

UNWIND $batch AS row
MERGE (p:Producto {id_producto: row.id_producto})
  ON CREATE SET p.nombre = row.nombre,
                p.categoria = row.categoria,
                p.precio_unitario = row.precio_unitario,
                p.stock_actual = row.stock_actual,
                p.activo = row.activo,
                p.total_consumos = row.total_consumos,
                p.unidades_consumidas = row.unidades_consumidas,
                p.total_facturado = row.total_facturado
  ON MATCH SET p.nombre = row.nombre,
               p.categoria = row.categoria,
               p.precio_unitario = row.precio_unitario,
               p.stock_actual = row.stock_actual,
               p.activo = row.activo,
               p.total_consumos = row.total_consumos,
               p.unidades_consumidas = row.unidades_consumidas,
               p.total_facturado = row.total_facturado;

UNWIND $batch AS row
MATCH (c:Cliente {id_cliente: row.id_cliente})
MATCH (h:HorarioClase {id_clase_horario: row.id_clase_horario})
MERGE (c)-[r:ASISTE_A]->(h)
  ON CREATE SET r.total_reservas = row.total_reservas,
                r.total_asistencias = row.total_asistencias,
                r.ultima_fecha_clase = row.ultima_fecha_clase
  ON MATCH SET r.total_reservas = row.total_reservas,
               r.total_asistencias = row.total_asistencias,
               r.ultima_fecha_clase = row.ultima_fecha_clase;

UNWIND $batch AS row
MATCH (h:HorarioClase {id_clase_horario: row.id_clase_horario})
MATCH (o:Coach {id_coach: row.id_coach})
MERGE (h)-[r:IMPARTIDA_POR]->(o)
  ON CREATE SET r.id_entrenamiento = row.id_entrenamiento
  ON MATCH SET r.id_entrenamiento = row.id_entrenamiento;

UNWIND $batch AS row
MATCH (c:Cliente {id_cliente: row.id_cliente})
MATCH (p:Producto {id_producto: row.id_producto})
MERGE (c)-[r:CONSUME]->(p)
  ON CREATE SET r.total_consumos = row.total_consumos,
                r.unidades_consumidas = row.unidades_consumidas,
                r.total_facturado = row.total_facturado
  ON MATCH SET r.total_consumos = row.total_consumos,
               r.unidades_consumidas = row.unidades_consumidas,
               r.total_facturado = row.total_facturado;
