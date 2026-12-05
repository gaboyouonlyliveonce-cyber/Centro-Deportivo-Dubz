# Guía de respaldo y restauración con Databasus

Estado: **PENDIENTE MANUAL** para la configuración de la interfaz de Databasus. La GUI no se automatizó por API/credencial; los pasos exactos están abajo.

## Alternativa CLI verificable

Desde la raíz del repositorio, con `POSTGRES_DB` leído de `.env` sin imprimirlo:

```bash
set -a; source .env; set +a
docker exec -u postgres postgres pg_dump -Fc -d "$POSTGRES_DB" > /tmp/dubz_backup.dump
docker exec -u postgres postgres createdb dubz_restore_test
docker exec -i -u postgres postgres pg_restore -d dubz_restore_test < /tmp/dubz_backup.dump
docker exec -u postgres postgres psql -d dubz_restore_test -Atc "SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'"
docker exec -u postgres postgres dropdb dubz_restore_test
```

El último conteo debe ser `12` (11 tablas OLTP + `auditoria_consumos`). El borrado de `dubz_restore_test` afecta solo a la base temporal creada por esta prueba.

## Pasos en la interfaz de Databasus

1. Abrir `http://localhost:4005` e iniciar sesión con el administrador definido en `.env`.
2. Crear un datasource PostgreSQL:
   - Host: `postgres`, puerto `5432`.
   - Base: valor de `POSTGRES_DB`.
   - Usuario: valor de `POSTGRES_USER`.
   - Contraseña: valor de `POSTGRES_PASSWORD`.
3. Crear una tarea de respaldo lógico diario sobre ese datasource, con retención de 7 copias como mínimo.
4. Ejecutar un respaldo manual y guardar el identificador/fecha que muestre la UI.
5. Para la restauración de prueba, crear una base aislada `dubz_restore_test`, borrar una fila ficticia en esa base y restaurar el respaldo manual sobre ella.
6. Verificar en la base restaurada que la fila ficticia reaparece y que el conteo de tablas es `12`.

No se afirma que los pasos 1-6 ya fueron ejecutados: quedan como `PENDIENTE MANUAL`.
