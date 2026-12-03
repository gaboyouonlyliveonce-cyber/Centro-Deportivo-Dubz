# Resultados reales de EXPLAIN (ANALYZE, BUFFERS)

Ejecutado en vivo sobre `centro_deportivo` con `scripts/monitoring/optimizacion_explain.sql` tras la reproducción limpia final de 2026-11-30. La tabla `consumos_pendientes` tiene 100,004 filas. Cada consulta se corrió 3 veces; se reporta la tercera con caché caliente.

| Escenario | Tiempo (3ª corrida) | Acceso principal sobre `consumos_pendientes` | Filas devueltas |
| :--- | ---: | :--- | ---: |
| A. Consulta lenta sin índice parcial final | 24.220 ms | `Bitmap Heap Scan` + `Bitmap Index Scan on idx_consumos_cliente_estado` | 9,097 |
| B. Consulta reescrita sin índice parcial final | 3.653 ms | `Bitmap Heap Scan` + `Bitmap Index Scan on idx_consumos_cliente_estado` | 785 |
| D. Consulta lenta con índice parcial final | 35.767 ms | `Bitmap Heap Scan` + `Bitmap Index Scan on idx_consumos_pendientes_prod_fecha` | 9,097 |
| E. Consulta reescrita con índice parcial final | 0.655 ms | `Bitmap Index Scan on idx_consumos_pendientes_prod_fecha` | 161 |

Tamaños observados:

- Tabla `consumos_pendientes`: `8248 kB`.
- Índice parcial `idx_consumos_pendientes_prod_fecha`: `328 kB`.
- Índice temporal equivalente en la prueba de escrituras: `400 kB`.

Costo de escritura sobre inserción de 100,004 filas:

| Escenario | Tiempo | Buffers locales relevantes |
| :--- | ---: | :--- |
| Sin índice secundario | 213.558 ms | `local hit=102062 dirtied=1031 written=1043` |
| Con índice parcial | 267.575 ms | `local hit=121870 read=4 dirtied=1084 written=2167` |

Diferencia observada: `+54.017 ms` (~25.3%) al mantener el índice parcial durante la carga.

Conclusión medible: la reescritura SARGable reduce de `24.220 ms` a `0.655 ms` cuando se combina con el índice parcial, y de `24.220 ms` a `3.653 ms` aun sin ese índice final. El índice parcial es usado por el plan (`Bitmap Index Scan on idx_consumos_pendientes_prod_fecha`) y conserva un tamaño de `328 kB` frente a `8248 kB` de la tabla. La consulta lenta no se beneficia de forma decisiva porque `EXTRACT(YEAR ...)` sigue siendo no SARGable.

Nota de honestidad: el escenario "antes" no muestra un `Seq Scan` puro porque ya existe `idx_consumos_cliente_estado` en `01_schema_centro_deportivo.sql`; el plan usa ese índice previo. La comparación válida es entre ese plan y el plan que usa el índice parcial creado para la Sección 2.2.
