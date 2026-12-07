-- Minimal seeds the db tests assume exist (they otherwise create their own throwaway rows).
-- test_data_admin.py picks `LIMIT 1` from six catalogs; test_lista_editor.py #11 needs a
-- cat_tipo_gasto row; the importer auto-creates its *_LEGACY formatos itself.
INSERT INTO cat_region (nombre, descripcion) VALUES
    ('Golfo de California', 'Seed de pruebas');

INSERT INTO cat_formato_origen (codigo, nombre, descripcion) VALUES
    ('BOCA_ALAMO_V2', 'Boca del Álamo', 'Seed de pruebas');

INSERT INTO cat_comunidad (nombre, es_aprobado, estado) VALUES
    ('Boca del Álamo', true, 'aprobado');

INSERT INTO cat_zona_pesca (nombre, region_id, es_aprobado, estado)
SELECT 'Bahía de La Paz', id, true, 'aprobado' FROM cat_region LIMIT 1;

INSERT INTO cat_area_pesca (nombre, zona_pesca_id, es_aprobado, estado)
SELECT 'CS-Rodadero a El Morrito', id, true, 'aprobado' FROM cat_zona_pesca LIMIT 1;

INSERT INTO cat_sitio_pesca (nombre, area_pesca_id, es_aprobado, estado)
SELECT 'El Mechudo', id, true, 'aprobado' FROM cat_area_pesca LIMIT 1;

INSERT INTO cat_cooperativa (nombre, es_aprobado, estado) VALUES
    ('Cooperativa de prueba', true, 'aprobado');

INSERT INTO cat_pescador (nombre, es_aprobado, estado) VALUES
    ('Pescador de prueba', true, 'aprobado');

INSERT INTO cat_tecnico (nombre, iniciales, es_aprobado, estado) VALUES
    ('PRUEBAS — no usar en campo', 'ZZ', true, 'aprobado');

INSERT INTO cat_especie (nombre_comun, nombre_cientifico, es_aprobado, estado) VALUES
    ('Huachinango', 'Lutjanus peru', true, 'aprobado');

INSERT INTO cat_tipo_arte (nombre, es_aprobado, estado) VALUES
    ('Piola', true, 'aprobado');
INSERT INTO cat_tipo_anzuelo (nombre, es_aprobado, estado) VALUES
    ('Circular', true, 'aprobado');
INSERT INTO cat_tipo_operacion (nombre, es_aprobado, estado) VALUES
    ('Fondo', true, 'aprobado');
INSERT INTO cat_tipo_fondo (nombre, es_aprobado, estado) VALUES
    ('Arena', true, 'aprobado');

INSERT INTO cat_tipo_gasto (nombre) VALUES
    ('Gasolina'), ('Anzuelos'), ('Destorcedores'), ('Plomadas'), ('Piola'), ('Otro');
INSERT INTO cat_tipo_viento (nombre) VALUES ('Calma');
INSERT INTO cat_tipo_luna  (nombre) VALUES ('Llena');
INSERT INTO cat_tipo_marea (nombre) VALUES ('Alta');
INSERT INTO cat_tipo_interaccion_etp (codigo, nombre) VALUES
    ('LIBERADO_SIN_DANO', 'Liberado sin daño'),
    ('LIBERADO_CON_DANO', 'Liberado con daño'),
    ('NO_LIBERADO', 'No liberado'),
    ('NO_SOBREVIVIO', 'No sobrevivió'),
    ('OTRO', 'Otro');

-- Proposal whitelist as of migration 0018.
INSERT INTO catalogo_config (tabla, permite_propuestas) VALUES
    ('cat_pescador', true), ('cat_embarcacion', true), ('cat_sitio_pesca', true),
    ('cat_especie', true), ('cat_tipo_arte', true);

INSERT INTO _migrations (id) VALUES ('derived-test-schema (see 10_schema.sql header)');
