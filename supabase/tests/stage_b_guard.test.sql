-- Guards for 20261205100000: refuse on drift, change nothing.
\set QUIET 1
SET client_min_messages = notice;
CREATE TEMP TABLE fp AS SELECT (SELECT md5(string_agg(policyname||cmd,'|' ORDER BY policyname)) FROM pg_policies WHERE tablename='ai_chat_messages') AS pol,
  (SELECT count(*) FROM information_schema.columns WHERE table_name='profiles') AS cols;
-- 1) drifted handle_new_user
CREATE OR REPLACE FUNCTION public.handle_new_user() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN INSERT INTO public.profiles(id,email,track,account_type) VALUES (NEW.id,NEW.email,'adults','adult') ON CONFLICT DO NOTHING; RETURN NEW; END $$;
\set ON_ERROR_STOP 0
\i :root/supabase/migrations/20261205100000_account_setup_and_adult_confirmation.sql
\set ON_ERROR_STOP 1
DO $$ BEGIN
  PERFORM test.assert_eq('drifted handle_new_user: nothing created or changed',
    (to_regprocedure('public.complete_account_setup(text,boolean)') IS NULL
     AND (SELECT count(*) FROM information_schema.columns WHERE table_name='profiles') = (SELECT cols FROM fp)
     AND (SELECT md5(string_agg(policyname||cmd,'|' ORDER BY policyname)) FROM pg_policies WHERE tablename='ai_chat_messages') = (SELECT pol FROM fp))::text, 'true');
END $$;
