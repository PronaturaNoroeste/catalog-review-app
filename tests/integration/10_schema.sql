-- Test schema for the LOCAL ephemeral database (integration tests).
--
-- ⚠️ DERIVED, not authoritative. The real schema lives in supabase-backend/migrations
-- (0001–0019), which is not reachable from this machine; this DDL was reconstructed on
-- 2026-12-07 from docs/Diccionario_de_Datos.md (generated from migrations 0001–0016)
-- plus the console code's own SQL (the live source of truth for columns the tests touch).
-- Known deviations, all deliberate (see docs/INTEGRATION_TESTS.md):
--   * PostGIS geometry columns (limite/ubicacion) are TEXT stubs — no PostGIS in the
--     bundled Postgres, and no test touches geometry.
--   * No RLS policies, no crear_faena_completa / merge_catalog_by_name — tests run as
--     superuser and never call the RPCs.
--   * usuario.id has no FK to auth.users (tests insert bare UUIDs; dev behaves the same).
--   * carnada.kg_aprox CHECK is >= 0 (the importer writes 0 when the source has none).

-- ---------- enums ----------
CREATE TYPE tipo_registro_enum        AS ENUM ('MASIVO','BITACORA');
CREATE TYPE procesado_enum            AS ENUM ('ENTERO','EVISCERADO','NA');
CREATE TYPE sexo_enum                 AS ENUM ('MACHO','HEMBRA','INDETERMINADO','NA');
CREATE TYPE madurez_nikolsky_enum     AS ENUM ('NA','1','2','3','4','5','6');
CREATE TYPE origen_carnada_enum       AS ENUM ('COMPRADA','PESCADA','NA');
CREATE TYPE tipo_lugar_muestreo_enum  AS ENUM ('PESCADERIA','PARAJE','ND');
CREATE TYPE tipo_dato_campo_enum      AS ENUM ('TEXT','NUMERIC','BOOLEAN','DATE','TIME','SELECT');
CREATE TYPE grupo_taxonomico_enum     AS ENUM ('PEZ','ELASMOBRANQUIO','CRUSTACEO','MOLUSCO',
                                               'EQUINODERMO','REPTIL','MAMIFERO','AVE','OTRO','NA');
CREATE TYPE estado_catalogo_enum      AS ENUM ('pendiente','aprobado','rechazado','fusionado');
CREATE TYPE estado_formulario_enum    AS ENUM ('borrador','publicado','archivado');
CREATE TYPE rol_usuario_enum          AS ENUM ('TECNICO','ADMINISTRADOR','ANALISTA');

-- ---------- catalogs ----------
-- Closed-vocabulary catalogs (SIN_APROBACION in lista_editor.py / the capture app):
-- NO es_aprobado / estado / propuesto_* columns.
CREATE TABLE cat_formato_origen (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo      text UNIQUE,
    nombre      text,
    descripcion text,
    activo      boolean DEFAULT true,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE cat_region (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre      text,
    descripcion text,
    activo      boolean DEFAULT true,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE cat_tipo_gasto (
    id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre text
);
CREATE TABLE cat_tipo_viento (
    id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre text
);
CREATE TABLE cat_tipo_luna (
    id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre text
);
CREATE TABLE cat_tipo_marea (
    id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre text
);
CREATE TABLE cat_tipo_interaccion_etp (
    id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo text UNIQUE,
    nombre text
);

-- Curable catalogs: es_aprobado + the 0003 proposal lifecycle.
-- (catalog_resolver._approvable_catalogs discovers this set live via information_schema.)
CREATE TABLE cat_zona_pesca (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre       text,
    region_id    uuid REFERENCES cat_region(id),
    limite       text,                                   -- geometry stub (no PostGIS)
    es_aprobado  boolean DEFAULT false,
    estado       estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);
CREATE TABLE cat_area_pesca (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    zona_pesca_id uuid NOT NULL REFERENCES cat_zona_pesca(id),
    limite        text,                                  -- geometry stub
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz,
    UNIQUE (zona_pesca_id, nombre)
);
CREATE TABLE cat_sitio_pesca (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    area_pesca_id uuid REFERENCES cat_area_pesca(id),
    ubicacion     text,                                  -- geometry stub
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz,
    UNIQUE (area_pesca_id, nombre)
);
CREATE TABLE cat_comunidad (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    tipo_lugar_muestreo tipo_lugar_muestreo_enum DEFAULT 'ND',
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);
CREATE TABLE cat_cooperativa (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    rfc           text,
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);
CREATE TABLE cat_embarcacion (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre         text,
    cooperativa_id uuid REFERENCES cat_cooperativa(id),
    es_aprobado    boolean DEFAULT false,
    estado         estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por  uuid,
    propuesto_at   timestamptz,
    UNIQUE (cooperativa_id, nombre)
);
CREATE TABLE cat_pescador (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre         text,
    cooperativa_id uuid REFERENCES cat_cooperativa(id),
    es_aprobado    boolean DEFAULT false,
    estado         estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por  uuid,
    propuesto_at   timestamptz,
    UNIQUE (nombre, cooperativa_id)
);
CREATE TABLE cat_tecnico (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    iniciales     text,
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);
CREATE TABLE cat_especie (
    id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre_comun       text NOT NULL,
    nombre_cientifico  text NOT NULL DEFAULT 'Pendiente',
    grupo_taxonomico   grupo_taxonomico_enum,
    es_etp             boolean DEFAULT false,
    apta_carnada       boolean DEFAULT false,
    longitud_maxima_cm numeric,
    es_aprobado        boolean DEFAULT false,
    estado             estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por      uuid,
    propuesto_at       timestamptz,
    UNIQUE (nombre_comun, nombre_cientifico)
);
CREATE TABLE cat_tipo_arte (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text UNIQUE,                 -- UNIQUE(nombre), no NULL escape (the 0018 story)
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);
CREATE TABLE cat_tipo_anzuelo (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);
CREATE TABLE cat_tipo_operacion (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);
CREATE TABLE cat_tipo_fondo (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre        text,
    es_aprobado   boolean DEFAULT false,
    estado        estado_catalogo_enum DEFAULT 'pendiente',
    propuesto_por uuid,
    propuesto_at  timestamptz
);

-- ---------- formularios ----------
CREATE TABLE formulario (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nombre            text,
    formato_origen_id uuid REFERENCES cat_formato_origen(id),
    version           numeric(4,2),
    estado            estado_formulario_enum NOT NULL DEFAULT 'borrador',
    definicion        jsonb NOT NULL,
    constantes        jsonb,
    created_by        text,
    created_at        timestamptz NOT NULL DEFAULT now(),
    published_at      timestamptz,
    UNIQUE (formato_origen_id, version)
);
CREATE TABLE campo_formulario (
    id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    codigo            text UNIQUE,
    etiqueta          text,
    tipo_dato         tipo_dato_campo_enum,
    opciones_json     jsonb,
    formato_origen_id uuid REFERENCES cat_formato_origen(id),
    formulario_id     uuid REFERENCES formulario(id),
    activo            boolean DEFAULT true,
    orden             int
);
CREATE TABLE lista_opcion (
    id                bigserial PRIMARY KEY,
    formato_origen_id uuid NOT NULL REFERENCES cat_formato_origen(id) ON DELETE CASCADE,
    lista             text NOT NULL,
    tabla             text NOT NULL,
    registro_id       uuid NOT NULL,
    importancia       int  NOT NULL DEFAULT 0,
    UNIQUE (formato_origen_id, lista, registro_id)
);

-- ---------- faena + children ----------
CREATE TABLE faena (
    id                      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    legacy_id               text,
    codigo_formato          text,
    formato_origen_id       uuid NOT NULL REFERENCES cat_formato_origen(id),
    tipo_registro           tipo_registro_enum NOT NULL DEFAULT 'MASIVO',
    fecha                   date NOT NULL,
    comunidad_id            uuid NOT NULL REFERENCES cat_comunidad(id),
    sitio_pesca_id          uuid NOT NULL REFERENCES cat_sitio_pesca(id),
    area_pesca_id           uuid REFERENCES cat_area_pesca(id),
    zona_pesca_id           uuid REFERENCES cat_zona_pesca(id),
    latitud_legacy          numeric(9,6),
    longitud_legacy         numeric(9,6),
    embarcacion_id          uuid REFERENCES cat_embarcacion(id),
    cooperativa_id          uuid REFERENCES cat_cooperativa(id),
    capitan_id              uuid NOT NULL REFERENCES cat_pescador(id),
    tecnico_id              uuid NOT NULL REFERENCES cat_tecnico(id),
    encargado_lugar         text,
    num_pescadores          int CHECK (num_pescadores > 0),
    gasolina_lts            numeric(8,2) CHECK (gasolina_lts >= 0),
    motor_hp                numeric(6,1) CHECK (motor_hp > 0),
    marca_motor             text,
    tiempo_efectivo_pesca_h numeric(6,2) CHECK (tiempo_efectivo_pesca_h > 0),  -- nullable since 0017
    dias_efectivos_pesca    int,
    profundidad_min_brazas  numeric(6,2) CHECK (profundidad_min_brazas >= 0),
    profundidad_max_brazas  numeric(6,2) CHECK (profundidad_max_brazas >= 0),
    tipo_fondo_id           uuid REFERENCES cat_tipo_fondo(id),
    viento_id               uuid REFERENCES cat_tipo_viento(id),
    luna_id                 uuid REFERENCES cat_tipo_luna(id),
    marea_id                uuid REFERENCES cat_tipo_marea(id),
    estado_tiempo           text,
    corriente               text,
    observaciones           text,
    region_id               uuid REFERENCES cat_region(id),
    dias_jornada            int CHECK (dias_jornada >= 1),
    hora_salida             text,
    hora_llegada            text,
    formulario_id           uuid REFERENCES formulario(id),
    formulario_version      numeric(4,2),
    created_at              timestamptz NOT NULL DEFAULT now(),
    updated_at              timestamptz NOT NULL DEFAULT now(),
    created_by              text,
    synced_at               timestamptz,
    device_id               text,
    CHECK (profundidad_max_brazas IS NULL OR profundidad_min_brazas IS NULL
           OR profundidad_max_brazas >= profundidad_min_brazas)
);
CREATE UNIQUE INDEX faena_legacy_id_key ON faena (legacy_id) WHERE legacy_id IS NOT NULL;
CREATE UNIQUE INDEX faena_natural_key
    ON faena (fecha, embarcacion_id, comunidad_id, tipo_registro) WHERE legacy_id IS NULL;
CREATE INDEX ON faena (fecha);
CREATE INDEX ON faena (comunidad_id);
CREATE INDEX ON faena (tecnico_id);

CREATE OR REPLACE FUNCTION touch_updated_at() RETURNS trigger LANGUAGE plpgsql AS
$$ BEGIN NEW.updated_at := now(); RETURN NEW; END $$;
CREATE TRIGGER trg_faena_updated BEFORE UPDATE ON faena
    FOR EACH ROW EXECUTE FUNCTION touch_updated_at();

CREATE TABLE faena_especie_objetivo (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id     uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    especie_id   uuid NOT NULL REFERENCES cat_especie(id),
    es_historico boolean NOT NULL DEFAULT false,
    UNIQUE (faena_id, especie_id)
);
CREATE TABLE faena_arte (
    id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id            uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    tipo_arte_id        uuid NOT NULL REFERENCES cat_tipo_arte(id),
    metodo              text,
    caida_m             numeric CHECK (caida_m >= 0),
    longitud_m          numeric CHECK (longitud_m >= 0),
    luz_malla_pulg      numeric CHECK (luz_malla_pulg >= 0),
    material            text,
    calibre_piola       text,
    tipo_anzuelo_id     uuid REFERENCES cat_tipo_anzuelo(id),
    numero_anzuelo      int CHECK (numero_anzuelo > 0),
    ancho_anzuelo       numeric CHECK (ancho_anzuelo > 0),
    largo_anzuelo       numeric CHECK (largo_anzuelo > 0),
    anzuelos_trabajando int,
    num_artes           int,
    num_lances          int,
    tiempo_remojo_h     numeric,
    ancho_boca_pulg     numeric,
    tipo_operacion_id   uuid REFERENCES cat_tipo_operacion(id),
    observaciones       text
);
CREATE TABLE captura (
    id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id         uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    especie_id       uuid NOT NULL REFERENCES cat_especie(id),
    categoria_tamano text,
    presentacion     text,
    captura_kg       numeric(10,3) NOT NULL CHECK (captura_kg >= 0),
    num_organismos   int CHECK (num_organismos >= 0),
    precio_kg        numeric(10,2) CHECK (precio_kg >= 0),
    tipo_captura     text CHECK (tipo_captura IN ('OBJETIVO','ACOMPANAMIENTO')),
    observaciones    text
);
CREATE TABLE medicion (
    id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id           uuid REFERENCES faena(id) ON DELETE CASCADE,
    captura_id         uuid REFERENCES captura(id) ON DELETE SET NULL,
    especie_id         uuid NOT NULL REFERENCES cat_especie(id),
    longitud_total_cm  numeric(7,2) NOT NULL CHECK (longitud_total_cm > 0),
    longitud_furcal_cm numeric(7,2) CHECK (longitud_furcal_cm > 0),
    longitud_sospechosa boolean NOT NULL DEFAULT false,
    peso_gr            numeric(10,2) CHECK (peso_gr > 0),
    procesado          procesado_enum DEFAULT 'NA',
    sexo               sexo_enum,
    peso_gonada_gr     numeric(8,2) CHECK (peso_gonada_gr >= 0),
    madurez_nikolsky   madurez_nikolsky_enum,
    tipo_anzuelo_id    uuid REFERENCES cat_tipo_anzuelo(id),
    numero_anzuelo     int,
    ancho_anzuelo      numeric,
    largo_anzuelo      numeric,
    observaciones      text
);
CREATE TABLE carnada (
    id                     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id               uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    especie_id             uuid REFERENCES cat_especie(id),
    nombre_libre           text,
    origen                 origen_carnada_enum,
    sitio_pesca_carnada_id uuid REFERENCES cat_sitio_pesca(id),
    sitio_libre            text,
    kg_aprox               numeric(8,2) NOT NULL CHECK (kg_aprox >= 0),
    arte_pesca_id          uuid REFERENCES cat_tipo_arte(id),
    CHECK (especie_id IS NOT NULL OR nombre_libre IS NOT NULL)
);
CREATE TABLE interaccion_etp (
    id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id            uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    especie_id          uuid REFERENCES cat_especie(id),
    tipo_interaccion_id uuid REFERENCES cat_tipo_interaccion_etp(id),
    cantidad            int CHECK (cantidad >= 1),
    observaciones       text
);
CREATE TABLE gasto (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id        uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    tipo_gasto_id   uuid REFERENCES cat_tipo_gasto(id),
    cantidad        numeric CHECK (cantidad >= 0),
    precio_unitario numeric CHECK (precio_unitario >= 0),
    monto_total     numeric(12,2) NOT NULL CHECK (monto_total >= 0),
    descripcion     text
);
CREATE TABLE recurso_ahorro (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id     uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    especie_id   uuid REFERENCES cat_especie(id),
    descripcion  text,
    kilos        numeric,
    monto_ahorro numeric NOT NULL
);
CREATE TABLE aportacion_imss (
    id       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id uuid NOT NULL UNIQUE REFERENCES faena(id) ON DELETE CASCADE,
    monto    numeric NOT NULL
);
CREATE TABLE valor_campo_faena (
    id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    faena_id            uuid NOT NULL REFERENCES faena(id) ON DELETE CASCADE,
    campo_formulario_id uuid NOT NULL REFERENCES campo_formulario(id),
    valor               text,
    UNIQUE (faena_id, campo_formulario_id)
);

-- ---------- users, governance, console ----------
CREATE TABLE usuario (
    id                uuid PRIMARY KEY,        -- = auth.users.id on Supabase (no FK: see header)
    nombre            text,
    email             text UNIQUE,
    rol               rol_usuario_enum NOT NULL,
    region_id         uuid REFERENCES cat_region(id),
    activo            boolean NOT NULL DEFAULT true,
    tecnico_id        uuid REFERENCES cat_tecnico(id),
    pescador_id       uuid REFERENCES cat_pescador(id),
    created_by        uuid,
    formato_origen_id uuid REFERENCES cat_formato_origen(id)
);
CREATE TABLE catalogo_config (
    tabla              text PRIMARY KEY,
    permite_propuestas boolean NOT NULL DEFAULT false
);
CREATE TABLE tecnico_comunidad (
    tecnico_id   uuid NOT NULL REFERENCES cat_tecnico(id),
    comunidad_id uuid NOT NULL REFERENCES cat_comunidad(id),
    PRIMARY KEY (tecnico_id, comunidad_id)
);
CREATE TABLE cambio_catalogo (
    id          bigserial PRIMARY KEY,
    tabla       text NOT NULL,
    registro_id uuid,
    accion      text NOT NULL,
    detalle     jsonb,
    usuario_id  uuid,                           -- deliberately no FK (see handoff.md)
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX ON cambio_catalogo (registro_id);
CREATE TABLE consulta_export (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    usuario_id uuid NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,
    nombre     text NOT NULL,
    config     jsonb NOT NULL,
    compartida boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (usuario_id, nombre)
);
CREATE TABLE _migrations (
    id         text PRIMARY KEY,
    applied_at timestamptz NOT NULL DEFAULT now()
);
