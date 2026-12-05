-- =============================================================================
-- ROLLBACK for supabase/migrations/20261203090000_teacher_invitation_only.sql
--
-- NOT a migration. Do not place this in supabase/migrations/. Run it manually in
-- the Supabase SQL editor only if you must undo the change.
--
-- WHAT THIS DOES
--   * Restores OPEN teacher self-registration: any signed-in account (including a
--     parent or adult account) can call self_register_as_teacher() and become a
--     teacher. This is the vulnerability the migration fixed.
--   * Restores the unthrottled redeem_teacher_code() grant (code brute-force path).
--   * Removes claim_teacher_invitation().
--
-- WHAT THIS DOES NOT DO (on purpose)
--   * It does not touch any user_roles row. Teachers created while the migration
--     was in place keep their role.
--   * It does not revert generate_teacher_code(). The stronger generator has no
--     dependency on the new function, and codes it already issued stay valid.
--   * It does not drop public.teacher_code_attempts (audit data). To remove it,
--     run the commented DROP at the bottom after exporting what you need.
--
-- ALSO REVERT THE APP: the new teacher-login page calls claim_teacher_invitation().
-- After this rollback it will fail until you revert that commit (git revert).
--
-- BEFORE RUNNING: confirm you accept open teacher registration again, ideally
-- only for a short window.
-- =============================================================================
BEGIN;

-- Original body from supabase/migrations/20260727090000_teacher_no_code.sql
CREATE OR REPLACE FUNCTION public.self_register_as_teacher()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = auth.uid() AND role = 'student') THEN
    RAISE EXCEPTION 'Student accounts cannot become teacher accounts';
  END IF;

  INSERT INTO public.user_roles (user_id, role)
  VALUES (auth.uid(), 'teacher')
  ON CONFLICT DO NOTHING;
END;
$$;
REVOKE ALL ON FUNCTION public.self_register_as_teacher() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.self_register_as_teacher() TO authenticated;

-- Restore the old redeem grant (exact grant from 20260715101211).
DO $$
BEGIN
  IF to_regprocedure('public.redeem_teacher_code(text)') IS NOT NULL THEN
    GRANT EXECUTE ON FUNCTION public.redeem_teacher_code(text) TO authenticated;
  END IF;
END $$;

DROP FUNCTION IF EXISTS public.claim_teacher_invitation(text);

NOTIFY pgrst, 'reload schema';
COMMIT;

-- Optional, destructive for the audit log only:
-- DROP TABLE IF EXISTS public.teacher_code_attempts;
