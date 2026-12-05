-- =============================================================================
-- Teacher registration: admin-issued invitation codes only, with server-side
-- throttling.
--
-- Replaces the open self-registration added in 20260727090000_teacher_no_code.sql.
--
-- Design notes
--  * Existing teacher roles are NOT touched (grandfathered). No user_roles row is
--    inserted, updated or deleted for existing accounts.
--  * The only way to become a teacher is claim_teacher_invitation(), which returns
--    a status text instead of raising on failure. Raising would roll back the
--    failed-attempt record and make throttling impossible.
--  * Throttling is keyed on user_id (5 failures/hour, 15/day), in a table clients
--    cannot read or write, so opening a new session or token cannot reset it.
--    There is no global cap, so abuse cannot lock out genuine new teachers.
--  * The old unthrottled redeem_teacher_code() is kept (body unchanged) but its
--    EXECUTE grant is removed, otherwise it would be a throttle bypass.
--  * Written to be safe to re-run and to fail loudly (before changing anything)
--    if the live schema is not what the repo expects.
--
-- NOT applied to any database by this repository change.
-- Rollback: docs/rollbacks/20261203090000_teacher_invitation_only.rollback.sql
-- =============================================================================

BEGIN;

-- 0) Preconditions: do not assume the live schema matches the repo.
DO $$
DECLARE missing text[] := ARRAY[]::text[];
BEGIN
  IF to_regclass('public.teacher_codes') IS NULL THEN missing := missing || 'table public.teacher_codes'; END IF;
  IF to_regclass('public.user_roles')    IS NULL THEN missing := missing || 'table public.user_roles';    END IF;
  IF to_regclass('public.profiles')      IS NULL THEN missing := missing || 'table public.profiles';      END IF;
  IF to_regprocedure('public.has_role(uuid, public.app_role)') IS NULL THEN missing := missing || 'function public.has_role(uuid, app_role)'; END IF;
  IF array_length(missing, 1) IS NOT NULL THEN
    RAISE EXCEPTION 'Refusing to apply: live schema differs from repo. Missing: %', array_to_string(missing, ', ');
  END IF;
END $$;

-- 1) Make sure the code-usage columns exist (they do if 20260715102030 was applied).
ALTER TABLE public.teacher_codes
  ADD COLUMN IF NOT EXISTS max_uses   int NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS use_count  int NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS revoked_at timestamptz;

-- Consistency repair (bookkeeping on the codes table only; touches no account):
-- a code that records a user (used_by) but whose counter is still 0 would look
-- unused to the new claim function and could be redeemed a second time. This is
-- the same statement 20260715102030 ran once; re-running it is harmless.
UPDATE public.teacher_codes SET use_count = 1 WHERE used_by IS NOT NULL AND use_count = 0;

-- 2) Attempt log. RLS on and no client privileges: only the SECURITY DEFINER
--    function below (and the service role) can touch it.
CREATE TABLE IF NOT EXISTS public.teacher_code_attempts (
  id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id      uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  succeeded    boolean NOT NULL,
  attempted_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_teacher_code_attempts_user_time
  ON public.teacher_code_attempts (user_id, attempted_at DESC);
CREATE INDEX IF NOT EXISTS idx_teacher_code_attempts_failed_time
  ON public.teacher_code_attempts (attempted_at DESC) WHERE NOT succeeded;

ALTER TABLE public.teacher_code_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.teacher_code_attempts FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.teacher_code_attempts TO service_role;

-- 3) The one supported way to become a teacher.
--    Returns: 'ok' | 'already_teacher' | 'invalid' | 'throttled' | 'not_eligible'
--    'invalid' deliberately covers unknown, expired, revoked, inactive and
--    used-up codes so the response cannot be used to probe which codes exist.
CREATE OR REPLACE FUNCTION public.claim_teacher_invitation(_code text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  _uid          uuid := auth.uid();
  _norm         text := upper(btrim(COALESCE(_code, '')));
  _acct         text;
  _track        text;
  tc            public.teacher_codes;
  _fail_hour    int;
  _fail_day     int;
  c_hour_limit   constant int := 5;    -- failed attempts per user per hour
  c_day_limit    constant int := 15;   -- failed attempts per user per 24 hours
BEGIN
  IF _uid IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  -- Serialise all claims so the failure counts below are exact under concurrency.
  -- Claiming is a rare operation, so one global lock is fine.
  PERFORM pg_advisory_xact_lock(hashtext('learnflow.claim_teacher_invitation'));

  -- Idempotent for existing teachers: consumes nothing.
  IF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _uid AND role = 'teacher') THEN
    RETURN 'already_teacher';
  END IF;

  -- Kids-product accounts (parents, legacy child accounts) and student-role
  -- accounts can never become teachers. Not counted as a failed code attempt.
  SELECT account_type, track INTO _acct, _track FROM public.profiles WHERE id = _uid;
  IF NOT FOUND
     OR _acct IN ('child', 'parent')
     OR _track = 'kids'
     OR EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _uid AND role = 'student') THEN
    RETURN 'not_eligible';
  END IF;

  -- Keep the log small.
  DELETE FROM public.teacher_code_attempts WHERE attempted_at < now() - interval '30 days';

  -- Throttle on failed attempts, PER USER only (hourly + daily). There is
  -- deliberately no global block: a global cap would let anyone who can create
  -- accounts lock every genuine new teacher out. Guessing is made infeasible by
  -- code strength (48-bit codes) instead; see generate_teacher_code below.
  -- Throttled calls are not logged, so the lock expires with the window.
  SELECT count(*) FILTER (WHERE attempted_at > now() - interval '1 hour'),
         count(*)
    INTO _fail_hour, _fail_day
    FROM public.teacher_code_attempts
   WHERE user_id = _uid AND NOT succeeded
     AND attempted_at > now() - interval '24 hours';

  IF _fail_hour >= c_hour_limit OR _fail_day >= c_day_limit THEN
    RETURN 'throttled';
  END IF;

  -- Look the code up (case-insensitive, trimmed). Cap the length to bound work.
  IF length(_norm) BETWEEN 1 AND 64 THEN
    SELECT * INTO tc FROM public.teacher_codes
     WHERE upper(code) = _norm
     ORDER BY created_at
     LIMIT 1
     FOR UPDATE;
  END IF;

  IF tc.id IS NULL
     OR NOT tc.active
     OR tc.revoked_at IS NOT NULL
     OR (tc.expires_at IS NOT NULL AND tc.expires_at < now())
     OR tc.use_count >= tc.max_uses THEN
    INSERT INTO public.teacher_code_attempts (user_id, succeeded) VALUES (_uid, false);
    RETURN 'invalid';
  END IF;

  UPDATE public.teacher_codes
     SET use_count = use_count + 1,
         used_by   = COALESCE(used_by, _uid),
         used_at   = COALESCE(used_at, now())
   WHERE id = tc.id;

  INSERT INTO public.user_roles (user_id, role) VALUES (_uid, 'teacher') ON CONFLICT DO NOTHING;
  INSERT INTO public.teacher_code_attempts (user_id, succeeded) VALUES (_uid, true);
  RETURN 'ok';
END;
$$;

REVOKE ALL ON FUNCTION public.claim_teacher_invitation(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_teacher_invitation(text) TO authenticated;

-- 4) Close the open registration path. The function is kept (old cached clients
--    get a clear error) but nobody can call it, and it grants nothing.
CREATE OR REPLACE FUNCTION public.self_register_as_teacher()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
  RAISE EXCEPTION 'Teacher registration requires an invitation code';
END;
$$;
REVOKE ALL ON FUNCTION public.self_register_as_teacher() FROM PUBLIC, anon, authenticated;

-- 5) The old redeem function has no throttle. Keep it, remove the client grant.
DO $$
BEGIN
  IF to_regprocedure('public.redeem_teacher_code(text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.redeem_teacher_code(text) FROM PUBLIC, anon, authenticated;
  END IF;
END $$;

-- 6) Stronger code generation. Existing codes were TCH-/TN- plus only 16-32 bits
--    from random()+md5. New codes use 48 bits from the CSPRNG behind
--    gen_random_uuid(); the first 12 hex digits avoid the fixed UUID version and
--    variant nibbles. Signatures and return types are unchanged. Codes already
--    issued stay valid until used, expired or revoked by an admin.
CREATE OR REPLACE FUNCTION public.generate_teacher_code(
  _expires_at timestamptz DEFAULT NULL,
  _max_uses   int         DEFAULT 1,
  _prefix     text        DEFAULT 'TCH'
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  new_code text;
  raw      text;
  attempts int := 0;
BEGIN
  IF NOT public.has_role(auth.uid(), 'admin') THEN
    RAISE EXCEPTION 'Admin only';
  END IF;

  LOOP
    raw := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
    new_code := upper(COALESCE(NULLIF(btrim(_prefix), ''), 'TCH'))
                || '-' || substr(raw, 1, 4) || '-' || substr(raw, 5, 4) || '-' || substr(raw, 9, 4);
    BEGIN
      INSERT INTO public.teacher_codes (code, created_by, expires_at, max_uses)
      VALUES (new_code, auth.uid(), _expires_at, GREATEST(_max_uses, 1));
      RETURN new_code;
    EXCEPTION WHEN unique_violation THEN
      attempts := attempts + 1;
      IF attempts >= 5 THEN RAISE EXCEPTION 'Could not generate a unique code'; END IF;
    END;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.generate_teacher_code(_expires_at timestamptz DEFAULT NULL)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
  RETURN public.generate_teacher_code(_expires_at, 1, 'TN');
END;
$$;

NOTIFY pgrst, 'reload schema';

COMMIT;
