CREATE TABLESPACE ts_dubz LOCATION '/var/lib/postgresql/tablespaces/ts1';

ALTER TABLE historial_marcas_clientes SET TABLESPACE ts_dubz;
