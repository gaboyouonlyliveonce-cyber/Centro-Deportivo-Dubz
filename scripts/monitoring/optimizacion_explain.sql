\set ON_ERROR_STOP on
\pset pager off

\echo '=== 0. ESTADO INICIAL SIN INDICE FINAL ==='
DROP INDEX IF EXISTS idx_consumos_pendientes_prod_fecha;
ANALYZE consumos_pendientes;
SELECT (SELECT count(*) FROM consumos_pendientes) AS filas_consumos,
       pg_size_pretty(pg_table_size('consumos_pendientes')) AS tabla,
       pg_size_pretty(pg_indexes_size('consumos_pendientes')) AS indices_existentes;
SELECT estado_pago, count(*) AS filas,
       round(100.0 * count(*) / sum(count(*)) OVER (), 2) AS pct
FROM consumos_pendientes GROUP BY estado_pago ORDER BY filas DESC;

\echo '=== A. CONSULTA LENTA SIN INDICE: corrida 3 de 3 ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.*, c.*, p.*, EXTRACT(YEAR FROM cp.fecha_consumo) AS anio
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE EXTRACT(YEAR FROM cp.fecha_consumo) = EXTRACT(YEAR FROM CURRENT_DATE)
  AND cp.estado_pago = 'PENDIENTE'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.*, c.*, p.*, EXTRACT(YEAR FROM cp.fecha_consumo) AS anio
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE EXTRACT(YEAR FROM cp.fecha_consumo) = EXTRACT(YEAR FROM CURRENT_DATE)
  AND cp.estado_pago = 'PENDIENTE'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.*, c.*, p.*, EXTRACT(YEAR FROM cp.fecha_consumo) AS anio
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE EXTRACT(YEAR FROM cp.fecha_consumo) = EXTRACT(YEAR FROM CURRENT_DATE)
  AND cp.estado_pago = 'PENDIENTE'
ORDER BY cp.fecha_consumo DESC;

\echo '=== B. CONSULTA REESCRITA SIN INDICE: corrida 3 de 3 ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.id_consumo, cp.fecha_consumo, cp.cantidad, cp.subtotal,
       c.nombre, c.apellido, p.nombre AS producto, p.categoria
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PENDIENTE'
  AND p.nombre = 'Electrolitos Sabor Mora 625ml'
  AND cp.fecha_consumo >= date_trunc('month', CURRENT_DATE::TIMESTAMP)
  AND cp.fecha_consumo < date_trunc('month', CURRENT_DATE::TIMESTAMP) + INTERVAL '1 month'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.id_consumo, cp.fecha_consumo, cp.cantidad, cp.subtotal,
       c.nombre, c.apellido, p.nombre AS producto, p.categoria
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PENDIENTE'
  AND p.nombre = 'Electrolitos Sabor Mora 625ml'
  AND cp.fecha_consumo >= date_trunc('month', CURRENT_DATE::TIMESTAMP)
  AND cp.fecha_consumo < date_trunc('month', CURRENT_DATE::TIMESTAMP) + INTERVAL '1 month'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.id_consumo, cp.fecha_consumo, cp.cantidad, cp.subtotal,
       c.nombre, c.apellido, p.nombre AS producto, p.categoria
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PENDIENTE'
  AND p.nombre = 'Electrolitos Sabor Mora 625ml'
  AND cp.fecha_consumo >= date_trunc('month', CURRENT_DATE::TIMESTAMP)
  AND cp.fecha_consumo < date_trunc('month', CURRENT_DATE::TIMESTAMP) + INTERVAL '1 month'
ORDER BY cp.fecha_consumo DESC;

\echo '=== C. CREAR INDICE PARCIAL FINAL ==='
CREATE INDEX idx_consumos_pendientes_prod_fecha
    ON consumos_pendientes (id_producto, fecha_consumo DESC)
    WHERE estado_pago = 'PENDIENTE';
ANALYZE consumos_pendientes;
SELECT pg_size_pretty(pg_relation_size('consumos_pendientes')) AS tamano_tabla,
       pg_size_pretty(pg_relation_size('idx_consumos_pendientes_prod_fecha')) AS tamano_indice_parcial;

\echo '=== D. CONSULTA LENTA CON INDICE: corrida 3 de 3 ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.*, c.*, p.*, EXTRACT(YEAR FROM cp.fecha_consumo) AS anio
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE EXTRACT(YEAR FROM cp.fecha_consumo) = EXTRACT(YEAR FROM CURRENT_DATE)
  AND cp.estado_pago = 'PENDIENTE'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.*, c.*, p.*, EXTRACT(YEAR FROM cp.fecha_consumo) AS anio
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE EXTRACT(YEAR FROM cp.fecha_consumo) = EXTRACT(YEAR FROM CURRENT_DATE)
  AND cp.estado_pago = 'PENDIENTE'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.*, c.*, p.*, EXTRACT(YEAR FROM cp.fecha_consumo) AS anio
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE EXTRACT(YEAR FROM cp.fecha_consumo) = EXTRACT(YEAR FROM CURRENT_DATE)
  AND cp.estado_pago = 'PENDIENTE'
ORDER BY cp.fecha_consumo DESC;

\echo '=== E. CONSULTA REESCRITA CON INDICE: corrida 3 de 3 ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.id_consumo, cp.fecha_consumo, cp.cantidad, cp.subtotal,
       c.nombre, c.apellido, p.nombre AS producto, p.categoria
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PENDIENTE'
  AND p.nombre = 'Electrolitos Sabor Mora 625ml'
  AND cp.fecha_consumo >= date_trunc('month', CURRENT_DATE::TIMESTAMP)
  AND cp.fecha_consumo < date_trunc('month', CURRENT_DATE::TIMESTAMP) + INTERVAL '1 month'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.id_consumo, cp.fecha_consumo, cp.cantidad, cp.subtotal,
       c.nombre, c.apellido, p.nombre AS producto, p.categoria
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PENDIENTE'
  AND p.nombre = 'Electrolitos Sabor Mora 625ml'
  AND cp.fecha_consumo >= date_trunc('month', CURRENT_DATE::TIMESTAMP)
  AND cp.fecha_consumo < date_trunc('month', CURRENT_DATE::TIMESTAMP) + INTERVAL '1 month'
ORDER BY cp.fecha_consumo DESC;
EXPLAIN (ANALYZE, BUFFERS)
SELECT cp.id_consumo, cp.fecha_consumo, cp.cantidad, cp.subtotal,
       c.nombre, c.apellido, p.nombre AS producto, p.categoria
FROM consumos_pendientes cp
JOIN clientes c ON c.id_cliente = cp.id_cliente
JOIN productos_recepcion p ON p.id_producto = cp.id_producto
WHERE cp.estado_pago = 'PENDIENTE'
  AND p.nombre = 'Electrolitos Sabor Mora 625ml'
  AND cp.fecha_consumo >= date_trunc('month', CURRENT_DATE::TIMESTAMP)
  AND cp.fecha_consumo < date_trunc('month', CURRENT_DATE::TIMESTAMP) + INTERVAL '1 month'
ORDER BY cp.fecha_consumo DESC;

\echo '=== F. COSTO DE ESCRITURA CON Y SIN INDICE PARCIAL ==='
CREATE TEMP TABLE bench_sin_indice (LIKE consumos_pendientes INCLUDING DEFAULTS INCLUDING GENERATED);
CREATE TEMP TABLE bench_con_indice (LIKE consumos_pendientes INCLUDING DEFAULTS INCLUDING GENERATED);
CREATE INDEX bench_idx_parcial ON bench_con_indice (id_producto, fecha_consumo DESC)
    WHERE estado_pago = 'PENDIENTE';
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
INSERT INTO bench_sin_indice
    (id_consumo, id_cliente, id_producto, cantidad, precio_unitario_congelado, estado_pago, fecha_consumo, fecha_pago)
SELECT id_consumo, id_cliente, id_producto, cantidad, precio_unitario_congelado, estado_pago, fecha_consumo, fecha_pago
FROM consumos_pendientes;
EXPLAIN (ANALYZE, BUFFERS, TIMING OFF)
INSERT INTO bench_con_indice
    (id_consumo, id_cliente, id_producto, cantidad, precio_unitario_congelado, estado_pago, fecha_consumo, fecha_pago)
SELECT id_consumo, id_cliente, id_producto, cantidad, precio_unitario_congelado, estado_pago, fecha_consumo, fecha_pago
FROM consumos_pendientes;
SELECT pg_size_pretty(pg_indexes_size('bench_con_indice')) AS tamano_indice_temporal;
DROP TABLE bench_sin_indice;
DROP TABLE bench_con_indice;

\echo '=== G. ESTADO FINAL CONSERVADO ==='
SELECT indexname, indexdef FROM pg_indexes
WHERE tablename = 'consumos_pendientes' AND indexname = 'idx_consumos_pendientes_prod_fecha';
