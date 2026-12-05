-- =============================================================================
-- Stage B: account setup for OAuth (Google) sign-ups + 18+ self-confirmation for
-- AI chat.  NOT applied to any database by this change. Independent of Stage A
-- (20261203090000) and of the exercise migration; it can be applied in any order.
--
-- Problem: a sign-up without track metadata (Google) silently becomes an ADULT
-- account with AI chat. Nobody is asked whether they are an adult or a parent.
--
-- Design (no existing account is modified):
--  * profiles.account_setup_required (default false) marks NEW sign-ups that arrived
--    without track/account_type metadata. Existing rows keep false.
--  * profiles.adult_confirmed_at / adult_confirmation_version record a SELF-DECLARED
--    18+ confirmation. It is a deterrent, not age verification.
--  * complete_account_setup(): one-time chooser result (adult + 18+ confirmation, or
--    parent/guardian). Only works while account_setup_required is true.
--  * confirm_adult_account(): lets an existing adult account self-confirm 18+.
--  * handle_new_user(): identical to drizzle 0001 except the two flags above.
--  * ai_chat_messages: reading own history unchanged; INSERT now needs the confirmation.
--  * Clients cannot write the new columns (profiles has column-level UPDATE grants and
--    these columns are not in the list).
--
-- Behaviour change to expect: existing ADULT accounts cannot use AI chat until they
-- tick the 18+ confirmation once (one click on the chat page). Kids/parent accounts are
-- unaffected; child AI stays disabled.
--
-- HARD-FAILS (changes nothing) if the live handle_new_user body differs from the repo's
-- drizzle 0001 version, or if an unexpected permissive INSERT/ALL policy on
-- ai_chat_messages would make the new INSERT rule meaningless.
-- Rollback: docs/rollbacks/20261205100000_account_setup_and_adult_confirmation.rollback.sql
-- =============================================================================
BEGIN;

DO $$
DECLARE missing text[] := ARRAY[]::text[]; h text;
BEGIN
  IF to_regclass('public.profiles') IS NULL THEN missing := missing || 'table profiles'; END IF;
  IF to_regclass('public.ai_chat_messages') IS NULL THEN missing := missing || 'table ai_chat_messages'; END IF;
  IF to_regprocedure('public.handle_new_user()') IS NULL THEN missing := missing || 'handle_new_user()'; END IF;
  IF to_regprocedure('public.has_role(uuid, public.app_role)') IS NULL THEN missing := missing || 'has_role(uuid, app_role)'; END IF;
  IF array_length(missing,1) IS NOT NULL THEN RAISE EXCEPTION 'Refusing to apply: missing %', array_to_string(missing, ', '); END IF;
  SELECT md5(prosrc) INTO h FROM pg_proc WHERE oid = 'public.handle_new_user()'::regprocedure;
  -- 1ae7a... = repo original (drizzle 0001); second value = this migration's own version (allows re-running).
  IF h NOT IN ('1ae7a33340217fe4e20e186feb4211dd', '245bd126700b7455770243da9e5ef345') THEN
    RAISE EXCEPTION 'Refusing to apply: live handle_new_user differs from the repo version (md5 %). Review it first.', h;
  END IF;
END $$;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS account_setup_required boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS adult_confirmed_at timestamptz,
  ADD COLUMN IF NOT EXISTS adult_confirmation_version integer;

-- handle_new_user: drizzle 0001 body + the two flags.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE meta jsonb := COALESCE(NEW.raw_user_meta_data,'{}'::jsonb); next_type text; next_track text; needs_setup boolean; confirmed timestamptz;
BEGIN
 IF meta->>'account_type'='child' THEN RAISE EXCEPTION 'Please register a parent account for the kids product'; END IF;
 next_type := CASE WHEN meta->>'track'='kids' OR meta->>'account_type'='parent' THEN 'parent' ELSE 'adult' END;
 next_track := CASE WHEN next_type='parent' THEN 'kids' ELSE 'adults' END;
 needs_setup := (meta->>'account_type' IS NULL AND meta->>'track' IS NULL);
 confirmed := CASE WHEN next_type='adult' AND NOT needs_setup AND meta->>'adult_confirmed'='true' THEN now() END;
 INSERT INTO public.profiles(id,full_name,email,track,account_type,account_setup_required,adult_confirmed_at,adult_confirmation_version)
 VALUES(NEW.id,COALESCE(meta->>'full_name',meta->>'name'),NEW.email,next_track,next_type,needs_setup,confirmed,CASE WHEN confirmed IS NOT NULL THEN 1 END)
 ON CONFLICT(id) DO NOTHING;
 RETURN NEW;
END $$;

-- One-time chooser result for accounts flagged account_setup_required.
CREATE OR REPLACE FUNCTION public.complete_account_setup(_choice text, _adult_confirmed boolean DEFAULT false)
RETURNS public.profiles LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE p public.profiles;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF public.has_role(auth.uid(),'teacher') OR public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Not a student account'; END IF;
  IF _choice IS NULL OR _choice NOT IN ('adult','parent') THEN RAISE EXCEPTION 'Invalid choice'; END IF;
  SELECT * INTO p FROM public.profiles WHERE id = auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Profile not found'; END IF;
  IF NOT p.account_setup_required THEN RETURN p; END IF;   -- already done: nothing can be changed here
  IF _choice = 'adult' THEN
    IF _adult_confirmed IS NOT TRUE THEN RAISE EXCEPTION 'Adult confirmation required'; END IF;
    UPDATE public.profiles SET track='adults', account_type='adult', account_setup_required=false,
           adult_confirmed_at=now(), adult_confirmation_version=1, updated_at=now()
     WHERE id = auth.uid() RETURNING * INTO p;
  ELSE
    UPDATE public.profiles SET track='kids', account_type='parent', account_setup_required=false, updated_at=now()
     WHERE id = auth.uid() RETURNING * INTO p;
  END IF;
  RETURN p;
END $$;
REVOKE ALL ON FUNCTION public.complete_account_setup(text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_account_setup(text, boolean) TO authenticated;

-- Existing adult accounts self-confirm 18+ (needed for AI chat). Idempotent.
CREATE OR REPLACE FUNCTION public.confirm_adult_account()
RETURNS timestamptz LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE p public.profiles;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT * INTO p FROM public.profiles WHERE id = auth.uid() FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Profile not found'; END IF;
  IF p.account_setup_required THEN RAISE EXCEPTION 'Finish account setup first'; END IF;
  IF p.account_type IS DISTINCT FROM 'adult' OR p.track IS DISTINCT FROM 'adults' THEN RAISE EXCEPTION 'Only adult accounts can confirm'; END IF;
  IF p.adult_confirmed_at IS NOT NULL THEN RETURN p.adult_confirmed_at; END IF;
  UPDATE public.profiles SET adult_confirmed_at = now(), adult_confirmation_version = 1, updated_at = now()
   WHERE id = auth.uid() RETURNING adult_confirmed_at INTO p.adult_confirmed_at;
  RETURN p.adult_confirmed_at;
END $$;
REVOKE ALL ON FUNCTION public.confirm_adult_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.confirm_adult_account() TO authenticated;

-- AI chat: own history stays readable; writing now needs the 18+ confirmation.
DROP POLICY IF EXISTS "Users manage own chat messages" ON public.ai_chat_messages;
DROP POLICY IF EXISTS "Adults manage own chat messages" ON public.ai_chat_messages;
DROP POLICY IF EXISTS "Adults read own chat messages" ON public.ai_chat_messages;
DROP POLICY IF EXISTS "Confirmed adults add own chat messages" ON public.ai_chat_messages;
CREATE POLICY "Adults read own chat messages" ON public.ai_chat_messages FOR SELECT TO authenticated
  USING (user_id = auth.uid() AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.account_type = 'adult' AND p.track = 'adults'));
CREATE POLICY "Confirmed adults add own chat messages" ON public.ai_chat_messages FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid() AND EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = auth.uid() AND p.account_type = 'adult' AND p.track = 'adults' AND p.adult_confirmed_at IS NOT NULL));

DO $$
DECLARE extra text;
BEGIN
  SELECT string_agg(policyname, ', ') INTO extra FROM pg_policies
   WHERE schemaname='public' AND tablename='ai_chat_messages' AND cmd IN ('INSERT','ALL') AND policyname <> 'Confirmed adults add own chat messages';
  IF extra IS NOT NULL THEN RAISE EXCEPTION 'Refusing to apply: other write policies on ai_chat_messages would bypass the 18+ rule: %', extra; END IF;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
