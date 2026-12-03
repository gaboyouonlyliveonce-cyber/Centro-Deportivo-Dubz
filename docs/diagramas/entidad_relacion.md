# Diagrama entidad-relacion

```mermaid
erDiagram
    USUARIOS {
        int id_usuario PK
        string username
        string email
        string password_hash
        string rol
        boolean activo
        timestamp creado_en
    }
    CLIENTES {
        int id_cliente PK
        int id_usuario FK
        string nombre
        string apellido
        string telefono
        decimal altura_cm
        decimal peso_inicial_kg
        date fecha_registro
        boolean activo
    }
    HISTORIAL_MARCAS_CLIENTES {
        int id_registro PK
        int id_cliente FK
        date fecha_medicion
        decimal peso_kg
        int max_reps_situps
        int max_reps_pushups
        int max_reps_pullups
        string observaciones
    }
    TIPOS_MEMBRESIA {
        int id_tipo_membresia PK
        string nombre_plan
        int duracion_dias
        decimal precio
        string descripcion
    }
    MEMBRESIAS_CLIENTES {
        int id_membresia PK
        int id_cliente FK
        int id_tipo_membresia FK
        date fecha_inicio
        date fecha_fin
        string estado
        boolean recordatorio_enviado
        timestamp fecha_ultimo_recordatorio
    }
    PRODUCTOS_RECEPCION {
        int id_producto PK
        string nombre
        string categoria
        decimal precio_unitario
        int stock_actual
        int stock_minimo
        boolean activo
    }
    CONSUMOS_PENDIENTES {
        int id_consumo PK
        int id_cliente FK
        int id_producto FK
        int cantidad
        decimal precio_unitario_congelado
        decimal subtotal
        string estado_pago
        timestamp fecha_consumo
        timestamp fecha_pago
    }
    ENTRENAMIENTOS {
        int id_entrenamiento PK
        int id_coach FK
        date fecha_sesion
        string titulo
        int duracion_objetivo_min
        string notas_coach
        timestamp creado_en
    }
    BLOQUES_ENTRENAMIENTO {
        int id_bloque PK
        int id_entrenamiento FK
        string tipo_bloque
        int orden_ejecucion
        int duracion_min
        string descripcion_ejercicios
        string equipamiento_requerido
    }
    CLASES_HORARIOS {
        int id_clase_horario PK
        int id_entrenamiento FK
        string dia_semana
        time hora_inicio
        time hora_fin
        int cupo_maximo
        boolean activo
    }
    RESERVAS_ASISTENCIAS {
        int id_reserva PK
        int id_clase_horario FK
        int id_cliente FK
        date fecha_clase
        string estado_asistencia
        timestamp fecha_registro
    }
    AUDITORIA_CONSUMOS {
        bigint id_auditoria PK
        int id_consumo
        int id_cliente
        decimal subtotal
        string estado_anterior
        string estado_nuevo
        boolean es_condonacion
        string usuario_sesion
        string aplicacion
        inet ip_cliente
        timestamp fecha_evento
    }
    VW_ESTADO_CUENTA_RECEPCION {
        int id_cliente
        string nombre_completo
        string telefono
        bigint articulos_pendientes
        decimal total_adeudo_mxn
    }
    VW_RECORDATORIOS_MEMBRESIA {
        int id_cliente
        string nombre
        string apellido
        string telefono
        string nombre_plan
        date fecha_fin
        int dias_vencida
        boolean recordatorio_enviado
        decimal total_adeudo_mxn
        string mensaje_recordatorio
    }
    VW_MARCAS_ACTUALES_CLIENTES {
        int id_cliente
        string nombre
        string apellido
        decimal altura_cm
        decimal peso_actual_kg
        int max_situps
        int max_pushups
        int max_pullups
        date ultima_actualizacion
    }
    VW_ENTRENAMIENTO_COMPLETO {
        int id_entrenamiento
        date fecha_sesion
        string titulo
        string head_coach
        int orden_ejecucion
        string tipo_bloque
        int duracion_min
        string descripcion_ejercicios
        string equipamiento_requerido
        bigint duracion_acumulada_min
    }
    VW_CLIENTES_ENMASCARADO {
        int id_cliente
        string nombre
        string apellido
        string telefono_enmascarado
        decimal altura_cm
        decimal peso_inicial_kg
        date fecha_registro
        boolean activo
    }
    VW_USUARIOS_ENMASCARADO {
        int id_usuario
        string username
        string email_enmascarado
        string password_hash_enmascarado
        string rol
        boolean activo
        timestamp creado_en
    }

    USUARIOS ||--o| CLIENTES : "id_usuario unico"
    USUARIOS ||--o{ ENTRENAMIENTOS : "id_coach"
    CLIENTES ||--o{ HISTORIAL_MARCAS_CLIENTES : "id_cliente"
    CLIENTES ||--o{ MEMBRESIAS_CLIENTES : "id_cliente"
    TIPOS_MEMBRESIA ||--o{ MEMBRESIAS_CLIENTES : "id_tipo_membresia"
    CLIENTES ||--o{ CONSUMOS_PENDIENTES : "id_cliente"
    PRODUCTOS_RECEPCION ||--o{ CONSUMOS_PENDIENTES : "id_producto"
    ENTRENAMIENTOS ||--o{ BLOQUES_ENTRENAMIENTO : "id_entrenamiento"
    ENTRENAMIENTOS ||--o{ CLASES_HORARIOS : "id_entrenamiento"
    CLASES_HORARIOS ||--o{ RESERVAS_ASISTENCIAS : "id_clase_horario"
    CLIENTES ||--o{ RESERVAS_ASISTENCIAS : "id_cliente"
    CONSUMOS_PENDIENTES ||..o{ AUDITORIA_CONSUMOS : "id_consumo logico"

    CLIENTES ||..o{ VW_ESTADO_CUENTA_RECEPCION : "proyeccion"
    CONSUMOS_PENDIENTES ||..o{ VW_ESTADO_CUENTA_RECEPCION : "proyeccion"
    CLIENTES ||..o{ VW_RECORDATORIOS_MEMBRESIA : "proyeccion"
    MEMBRESIAS_CLIENTES ||..o{ VW_RECORDATORIOS_MEMBRESIA : "proyeccion"
    CLIENTES ||..o{ VW_MARCAS_ACTUALES_CLIENTES : "proyeccion"
    HISTORIAL_MARCAS_CLIENTES ||..o{ VW_MARCAS_ACTUALES_CLIENTES : "proyeccion"
    ENTRENAMIENTOS ||..o{ VW_ENTRENAMIENTO_COMPLETO : "proyeccion"
    BLOQUES_ENTRENAMIENTO ||..o{ VW_ENTRENAMIENTO_COMPLETO : "proyeccion"
    USUARIOS ||..o{ VW_ENTRENAMIENTO_COMPLETO : "proyeccion"
    CLIENTES ||..o{ VW_CLIENTES_ENMASCARADO : "proyeccion"
    USUARIOS ||..o{ VW_USUARIOS_ENMASCARADO : "proyeccion"
```

Las entidades `VW_` son vistas, no tablas base. Las doce tablas base son las once entidades operativas mas `AUDITORIA_CONSUMOS`. `HISTORIAL_MARCAS_CLIENTES` reside en el tablespace `ts_dubz`. Las lineas discontinas representan relaciones logicas o proyecciones, no claves foraneas declaradas.
