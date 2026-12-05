-- If the live schema differs from the repo, the migration must stop BEFORE changing anything.
-- Simulates that by removing a required table in the throwaway database.
\set QUIET 1
SET client_min_messages = notice;

-- sanity: nothing from the migration exists yet, and open registration is still open
DO $$ BEGIN
  PERFORM test.assert_eq('before: claim function absent', (to_regprocedure('public.claim_teacher_invitation(text)') IS NULL)::text, 'true');
  PERFORM test.assert_eq('before: attempts table absent', (to_regclass('public.teacher_code_attempts') IS NULL)::text, 'true');
END $$;

DROP TABLE public.teacher_codes CASCADE;

\set ON_ERROR_STOP off
\i :root/supabase/migrations/20261203090000_teacher_invitation_only.sql
\set ON_ERROR_STOP on

ROLLBACK;  -- clear any aborted-transaction state left by the failed file

DO $$ BEGIN
  PERFORM test.assert_eq('guard: claim function was NOT created', (to_regprocedure('public.claim_teacher_invitation(text)') IS NULL)::text, 'true');
  PERFORM test.assert_eq('guard: attempts table was NOT created', (to_regclass('public.teacher_code_attempts') IS NULL)::text, 'true');
  PERFORM test.assert_eq('guard: self_register body NOT replaced (migration is all-or-nothing)',
    (SELECT (prosrc NOT LIKE '%requires an invitation code%')::text FROM pg_proc WHERE proname='self_register_as_teacher'), 'true');
  PERFORM test.assert_eq('guard: redeem grant NOT revoked',
    has_function_privilege('authenticated','public.redeem_teacher_code(text)','EXECUTE')::text, 'true');
END $$;
