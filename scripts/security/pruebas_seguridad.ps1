<#
 Pruebas de seguridad EN VIVO contra el contenedor postgres. Usa una sola sesion de
 superusuario con SET LOCAL ROLE para no depender de passwords ni TTY interactivo.
 Uso: powershell -File scripts\security\pruebas_seguridad.ps1
#>
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$envFile = Join-Path $root '.env'

if (Test-Path $envFile) {
    foreach ($line in Get-Content $envFile) {
        if ($line -match '^\s*([A-Z0-9_]+)=(.*)$') {
            [Environment]::SetEnvironmentVariable($matches[1], $matches[2])
        }
    }
}

$db = if ($env:POSTGRES_DB) { $env:POSTGRES_DB } else { 'centro_deportivo' }

$sql = @'
SELECT pg_has_role('reporting_user1', 'pg_read_all_stats', 'MEMBER') AS reporting_puede_leer_estadisticas;

DO $do$
DECLARE
    v_n BIGINT;
BEGIN
    SET LOCAL ROLE reporting_user1;
    SELECT count(*) INTO v_n FROM consumos_pendientes;

    BEGIN
        INSERT INTO productos_recepcion (nombre, categoria, precio_unitario)
        VALUES ('PRUEBA_SEGURIDAD_PS', 'AGUA', 1);
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo INSERT';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        CREATE TABLE prueba_reporting_ps (id INT);
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo CREATE TABLE';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        UPDATE consumos_pendientes SET estado_pago = 'CONDONADO' WHERE id_consumo = 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo UPDATE';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        DELETE FROM consumos_pendientes WHERE id_consumo = 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo DELETE';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        PERFORM password_hash FROM usuarios LIMIT 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo leer password_hash';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    BEGIN
        PERFORM telefono FROM clientes LIMIT 1;
        RAISE EXCEPTION 'FALLO: reporting_user1 pudo leer telefono real';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;

    SELECT count(*) INTO v_n FROM vw_clientes_enmascarado;
    RESET ROLE;
END
$do$;

DO $do$
DECLARE
    v_id    INT;
    v_audit INT;
BEGIN
    BEGIN
        SET LOCAL ROLE app_user1;

        INSERT INTO productos_recepcion (nombre, categoria, precio_unitario)
        VALUES ('PRUEBA_READWRITE_PS', 'AGUA', 1);

        SELECT id_consumo INTO v_id FROM consumos_pendientes
        WHERE estado_pago = 'PENDIENTE' ORDER BY id_consumo LIMIT 1;

        UPDATE consumos_pendientes SET estado_pago = 'CONDONADO' WHERE id_consumo = v_id;
        RESET ROLE;

        SELECT count(*) INTO v_audit FROM auditoria_consumos
        WHERE id_consumo = v_id AND es_condonacion;

        IF v_audit < 1 THEN
            RAISE EXCEPTION 'FALLO: trigger de auditoria no registro la condonacion';
        END IF;

        RAISE EXCEPTION 'rollback de pruebas' USING ERRCODE = 'P0001';
    EXCEPTION WHEN SQLSTATE 'P0001' THEN NULL;
    END;
END
$do$;

SELECT id_auditoria, id_consumo, estado_anterior, estado_nuevo, es_condonacion
FROM auditoria_consumos ORDER BY id_auditoria DESC LIMIT 5;
'@

$sql | docker exec -i -u postgres postgres psql -v ON_ERROR_STOP=1 -d $db
if ($LASTEXITCODE -ne 0) { throw 'Las pruebas de seguridad fallaron' }

Write-Host 'Pruebas de seguridad completadas'
