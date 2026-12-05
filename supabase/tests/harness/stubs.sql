-- Local-only stubs so the repo migrations can load into a throwaway Postgres.
-- NEVER run this against a real Supabase project.

DO $$ BEGIN CREATE ROLE anon NOLOGIN; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE authenticated NOLOGIN; EXCEPTION WHEN duplicate_object THEN NULL; END $$;
DO $$ BEGIN CREATE ROLE service_role NOLOGIN BYPASSRLS; EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE SCHEMA IF NOT EXISTS extensions;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

CREATE SCHEMA IF NOT EXISTS auth;
CREATE TABLE IF NOT EXISTS auth.users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text,
  raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb,
  email_confirmed_at timestamptz,
  last_sign_in_at timestamptz,
  banned_until timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS
$$ SELECT NULLIF(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
CREATE OR REPLACE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS
$$ SELECT NULLIF(current_setting('request.jwt.claim.role', true), '') $$;
CREATE OR REPLACE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS
$$ SELECT jsonb_build_object('sub', auth.uid(), 'role', auth.role()) $$;

GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

-- Mirror Supabase's default privileges for objects created in public.
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT EXECUTE ON FUNCTIONS TO anon, authenticated, service_role;

DO $$ BEGIN CREATE PUBLICATION supabase_realtime; EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ---- test helpers (schema "test" exists only in the throwaway DB) ----
CREATE SCHEMA IF NOT EXISTS test;
GRANT USAGE ON SCHEMA test TO PUBLIC;

-- Run a statement as a given role/user. Returns the first column of the first
-- row as text, or 'ERROR: <message>' if it failed. Never leaks role state.
CREATE OR REPLACE FUNCTION test.call_as(_uid uuid, _role text, _sql text)
RETURNS text LANGUAGE plpgsql AS $$
DECLARE r text;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', COALESCE(_uid::text, ''), true);
  PERFORM set_config('request.jwt.claim.role', _role, true);
  EXECUTE 'SET LOCAL ROLE ' || quote_ident(_role);
  BEGIN
    EXECUTE _sql INTO r;
  EXCEPTION WHEN OTHERS THEN
    r := 'ERROR: ' || SQLERRM;
  END;
  RESET ROLE;
  RETURN r;
END $$;

CREATE OR REPLACE FUNCTION test.assert_eq(_name text, _actual text, _expected text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF _actual IS DISTINCT FROM _expected THEN
    RAISE EXCEPTION 'FAIL [%]: expected %, got %', _name, COALESCE(_expected, 'NULL'), COALESCE(_actual, 'NULL');
  END IF;
  RAISE NOTICE 'PASS [%]', _name;
END $$;

CREATE OR REPLACE FUNCTION test.assert_like(_name text, _actual text, _pattern text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF _actual IS NULL OR _actual NOT LIKE _pattern THEN
    RAISE EXCEPTION 'FAIL [%]: expected like %, got %', _name, _pattern, COALESCE(_actual, 'NULL');
  END IF;
  RAISE NOTICE 'PASS [%]', _name;
END $$;

-- Create a confirmed auth user (fires the handle_new_user trigger like a real signup).
CREATE OR REPLACE FUNCTION test.make_user(_email text, _meta jsonb DEFAULT '{}'::jsonb)
RETURNS uuid LANGUAGE plpgsql AS $$
DECLARE v uuid;
BEGIN
  INSERT INTO auth.users(email, raw_user_meta_data, email_confirmed_at)
  VALUES (_email, _meta, now()) RETURNING id INTO v;
  RETURN v;
END $$;
