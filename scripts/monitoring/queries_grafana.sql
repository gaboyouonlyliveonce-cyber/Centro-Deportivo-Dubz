SET ROLE reporting_user1;

\echo '=== NEGOCIO 1: ingresos cobrados por categoria en el mes actual ==='
SELECT p.categoria,
       count(*) AS consumos,
       sum(cp.subtotal) AS ingresos
FROM consumos_pendientes cp
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PAGADO'
  AND cp.fecha_consumo >= date_trunc('month', CURRENT_DATE::TIMESTAMP)
  AND cp.fecha_consumo < date_trunc('month', CURRENT_DATE::TIMESTAMP) + INTERVAL '1 month'
GROUP BY p.categoria
ORDER BY ingresos DESC;

\echo '=== NEGOCIO 2: adeudo pendiente por producto ==='
SELECT p.nombre AS producto,
       count(*) AS consumos_pendientes,
       sum(cp.subtotal) AS adeudo
FROM consumos_pendientes cp
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PENDIENTE'
GROUP BY p.nombre
ORDER BY adeudo DESC;

\echo '=== NEGOCIO 3: membresias por estado ==='
SELECT m.estado,
       count(*) AS membresias,
       count(*) FILTER (WHERE m.fecha_fin < CURRENT_DATE) AS vencidas
FROM membresias_clientes m
GROUP BY m.estado
ORDER BY m.estado;

\echo '=== NEGOCIO 4: asistencia por dia de la semana ==='
SELECT ch.dia_semana,
       count(*) AS reservas,
       count(*) FILTER (WHERE ra.estado_asistencia = 'ASISTIO') AS asistencias
FROM reservas_asistencias ra
JOIN clases_horarios ch ON ch.id_clase_horario = ra.id_clase_horario
GROUP BY ch.dia_semana
ORDER BY ch.dia_semana;

\echo '=== OPERATIVO 1: conexiones activas y totales ==='
SELECT count(*) FILTER (WHERE state = 'active') AS activas,
       count(*) AS totales
FROM pg_stat_activity
WHERE datname = current_database();

\echo '=== OPERATIVO 2: hit ratio de cache ==='
SELECT round(100.0 * blks_hit / NULLIF(blks_hit + blks_read, 0), 2) AS hit_ratio_pct
FROM pg_stat_database
WHERE datname = current_database();

\echo '=== OPERATIVO 3: tamano total de las 10 tablas mas grandes ==='
SELECT relname AS tabla,
       pg_size_pretty(pg_total_relation_size(relid)) AS tamano
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC
LIMIT 10;

\echo '=== OPERATIVO 4: uso de indices de consumos_pendientes ==='
SELECT indexrelname AS indice,
       idx_scan,
       pg_size_pretty(pg_relation_size(indexrelid)) AS tamano
FROM pg_stat_user_indexes
WHERE relname = 'consumos_pendientes'
ORDER BY idx_scan DESC, indexrelname;

RESET ROLE;
