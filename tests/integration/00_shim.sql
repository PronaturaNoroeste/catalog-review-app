-- Supabase-environment shim for the LOCAL ephemeral test database.
-- Real Supabase ships these roles/schemas; a vanilla Postgres doesn't. Kept so the
-- real migrations (supabase-backend/migrations) can be applied on top the day that
-- repo is reachable again — and so GRANTs/auth.uid() references don't explode.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN;
  END IF;
END $$;

CREATE SCHEMA IF NOT EXISTS extensions;
-- gen_random_uuid() is builtin since PG 13; pgcrypto only matters if the real
-- migrations reference it, and the pgserver wheel ships no contrib — best effort.
DO $$
BEGIN
  CREATE EXTENSION IF NOT EXISTS pgcrypto;
EXCEPTION WHEN feature_not_supported OR undefined_file THEN
  RAISE NOTICE 'pgcrypto unavailable — relying on builtin gen_random_uuid()';
END $$;

CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (
    id    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    email text UNIQUE
);
-- Supabase's auth.uid() reads the JWT; locally it reads a session GUC so tests
-- could impersonate a user with:  SET request.jwt.claim.sub = '<uuid>';
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid
LANGUAGE sql STABLE AS
$$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
