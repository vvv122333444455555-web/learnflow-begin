-- Tests for 20261205100000_account_setup_and_adult_confirmation.sql (throwaway DB only).
\set QUIET 1
SET client_min_messages = notice;
CREATE TEMP TABLE ids (k text PRIMARY KEY, v uuid); GRANT ALL ON ids TO PUBLIC;
INSERT INTO ids SELECT 'adm',    test.make_user('adm@t.local');
INSERT INTO ids SELECT 'teach',  test.make_user('teach@t.local');
INSERT INTO ids SELECT 'adultE', test.make_user('ae@t.local', '{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'parent', test.make_user('par@t.local','{"track":"kids","account_type":"parent"}');
INSERT INTO ids SELECT 'googleOld', test.make_user('go@t.local', '{"name":"G Old"}');   -- pre-migration OAuth-style signup
INSERT INTO public.user_roles(user_id, role) SELECT v,'admin'   FROM ids WHERE k='adm';
INSERT INTO public.user_roles(user_id, role) SELECT v,'teacher' FROM ids WHERE k='teach';
CREATE OR REPLACE FUNCTION pg_temp.u(_k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v FROM ids WHERE k=_k $$;
CREATE OR REPLACE FUNCTION pg_temp.as_(_k text, _sql text) RETURNS text LANGUAGE sql AS $$ SELECT test.call_as(pg_temp.u(_k),'authenticated',_sql) $$;

-- BASELINE: the problem
DO $$ BEGIN
  PERFORM test.assert_eq('BASELINE: an OAuth-style signup silently becomes adult/adults',
    (SELECT account_type||'/'||track FROM public.profiles WHERE id=pg_temp.u('googleOld')), 'adult/adults');
  PERFORM test.assert_eq('BASELINE: ...and can already store AI chat messages',
    pg_temp.as_('googleOld', format('insert into public.ai_chat_messages(user_id,role,content) values (%L,''user'',''hi'') returning ''inserted''', pg_temp.u('googleOld'))), 'inserted');
END $$;
DELETE FROM public.ai_chat_messages;

-- fingerprint of every pre-existing profile column
CREATE TEMP TABLE before_fp AS
  SELECT id, md5(to_jsonb(p)::text) AS fp FROM public.profiles p;
CREATE TEMP TABLE before_other AS SELECT
  (SELECT md5(string_agg(u::text,'|' ORDER BY id)) FROM auth.users u) AS users,
  (SELECT md5(string_agg(r::text,'|' ORDER BY id)) FROM public.user_roles r) AS roles;

\i :root/supabase/migrations/20261205100000_account_setup_and_adult_confirmation.sql
\i :root/supabase/migrations/20261205100000_account_setup_and_adult_confirmation.sql

DO $$ BEGIN
  PERFORM test.assert_eq('existing profiles: every original column byte-identical (only new columns added)',
    (SELECT count(*)::text FROM public.profiles p JOIN before_fp b USING (id)
      WHERE md5((to_jsonb(p) - 'account_setup_required' - 'adult_confirmed_at' - 'adult_confirmation_version')::text) <> b.fp), '0');
  PERFORM test.assert_eq('existing profiles all have account_setup_required=false and no confirmation',
    (SELECT count(*)::text FROM public.profiles WHERE account_setup_required OR adult_confirmed_at IS NOT NULL), '0');
  PERFORM test.assert_eq('auth.users and user_roles untouched',
    (SELECT ((SELECT md5(string_agg(u::text,'|' ORDER BY id)) FROM auth.users u)=users AND (SELECT md5(string_agg(r::text,'|' ORDER BY id)) FROM public.user_roles r)=roles)::text FROM before_other), 'true');
END $$;

-- new sign-ups
INSERT INTO ids SELECT 'googleNew', test.make_user('gn@t.local', '{"name":"G New"}');
INSERT INTO ids SELECT 'googleNew2',test.make_user('gn2@t.local','{"name":"G New 2"}');
INSERT INTO ids SELECT 'googleNew3',test.make_user('gn3@t.local','{"name":"G New 3"}');
INSERT INTO ids SELECT 'adultOK',   test.make_user('ok@t.local', '{"track":"adults","account_type":"adult","adult_confirmed":"true"}');
INSERT INTO ids SELECT 'adultNo',   test.make_user('no@t.local', '{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'parentX',   test.make_user('px@t.local', '{"track":"kids","account_type":"parent","adult_confirmed":"true"}');
INSERT INTO ids SELECT 'oauthForged', test.make_user('of@t.local','{"adult_confirmed":"true"}');
DO $$ BEGIN
  PERFORM test.assert_eq('OAuth-style signup is flagged for account setup',
    (SELECT account_setup_required::text FROM public.profiles WHERE id=pg_temp.u('googleNew')), 'true');
  PERFORM test.assert_eq('OAuth-style signup is NOT confirmed as an adult',
    (SELECT (adult_confirmed_at IS NULL)::text FROM public.profiles WHERE id=pg_temp.u('googleNew')), 'true');
  PERFORM test.assert_eq('form signup with 18+ checkbox is confirmed, no setup needed',
    (SELECT (adult_confirmed_at IS NOT NULL AND NOT account_setup_required AND adult_confirmation_version=1)::text FROM public.profiles WHERE id=pg_temp.u('adultOK')), 'true');
  PERFORM test.assert_eq('form signup without the checkbox is not confirmed',
    (SELECT (adult_confirmed_at IS NULL AND NOT account_setup_required)::text FROM public.profiles WHERE id=pg_temp.u('adultNo')), 'true');
  PERFORM test.assert_eq('parent signup cannot be marked adult-confirmed via metadata',
    (SELECT (adult_confirmed_at IS NULL)::text FROM public.profiles WHERE id=pg_temp.u('parentX')), 'true');
  PERFORM test.assert_eq('metadata-only adult_confirmed on an OAuth-style signup is ignored',
    (SELECT (adult_confirmed_at IS NULL AND account_setup_required)::text FROM public.profiles WHERE id=pg_temp.u('oauthForged')), 'true');
END $$;
DO $$ DECLARE r text; BEGIN
  BEGIN
    PERFORM test.make_user('child@t.local','{"account_type":"child"}'); r := 'created';
  EXCEPTION WHEN OTHERS THEN r := 'refused'; END;
  PERFORM test.assert_eq('child account_type signups are still refused', r, 'refused');
END $$;

-- clients cannot write the new columns
DO $$ BEGIN
  PERFORM test.assert_like('client cannot set adult_confirmed_at directly',
    pg_temp.as_('adultNo', format('update public.profiles set adult_confirmed_at=now() where id=%L returning ''x''', pg_temp.u('adultNo'))), 'ERROR: permission denied%');
  PERFORM test.assert_like('client cannot clear account_setup_required directly',
    pg_temp.as_('googleNew', format('update public.profiles set account_setup_required=false where id=%L returning ''x''', pg_temp.u('googleNew'))), 'ERROR: permission denied%');
  PERFORM test.assert_like('client cannot change own track directly (pre-existing rule still holds)',
    pg_temp.as_('googleNew', format('update public.profiles set track=''kids'' where id=%L returning ''x''', pg_temp.u('googleNew'))), 'ERROR: permission denied%');
END $$;

-- chooser
DO $$ BEGIN
  PERFORM test.assert_like('chooser: adult without the 18+ box is refused',
    pg_temp.as_('googleNew','select (public.complete_account_setup(''adult'', false)).id::text'), 'ERROR:%Adult confirmation required%');
  PERFORM test.assert_eq('chooser: still flagged after a refused attempt',
    (SELECT account_setup_required::text FROM public.profiles WHERE id=pg_temp.u('googleNew')), 'true');
  PERFORM test.assert_like('chooser: invalid choice refused',
    pg_temp.as_('googleNew','select (public.complete_account_setup(''child'', true)).id::text'), 'ERROR:%Invalid choice%');
  PERFORM test.assert_like('chooser: adult with confirmation succeeds',
    pg_temp.as_('googleNew','select (public.complete_account_setup(''adult'', true)).account_type'), 'adult');
  PERFORM test.assert_eq('chooser: result stored (adult/adults, confirmed, no longer flagged)',
    (SELECT (account_type='adult' AND track='adults' AND adult_confirmed_at IS NOT NULL AND NOT account_setup_required)::text FROM public.profiles WHERE id=pg_temp.u('googleNew')), 'true');
  PERFORM test.assert_eq('chooser: cannot be re-run to flip the account to parent',
    pg_temp.as_('googleNew','select (public.complete_account_setup(''parent'', false)).account_type'), 'adult');
  PERFORM test.assert_like('chooser: parent choice',
    pg_temp.as_('googleNew2','select (public.complete_account_setup(''parent'', false)).track'), 'kids');
  PERFORM test.assert_eq('chooser: parent has NO adult confirmation',
    (SELECT (account_type='parent' AND adult_confirmed_at IS NULL AND NOT account_setup_required)::text FROM public.profiles WHERE id=pg_temp.u('googleNew2')), 'true');
  PERFORM test.assert_like('parent cannot self-confirm as adult afterwards',
    pg_temp.as_('googleNew2','select public.confirm_adult_account()::text'), 'ERROR:%Only adult accounts%');
  PERFORM test.assert_like('chooser: pending account cannot use confirm_adult_account',
    pg_temp.as_('googleNew3','select public.confirm_adult_account()::text'), 'ERROR:%Finish account setup first%');
  PERFORM test.assert_like('chooser: teachers refused', pg_temp.as_('teach','select (public.complete_account_setup(''adult'', true)).id::text'), 'ERROR:%Not a student account%');
  PERFORM test.assert_like('chooser: admins refused',   pg_temp.as_('adm','select (public.complete_account_setup(''adult'', true)).id::text'), 'ERROR:%Not a student account%');
  PERFORM test.assert_eq('chooser on an EXISTING adult account is a no-op (cannot convert it)',
    pg_temp.as_('adultE','select (public.complete_account_setup(''parent'', false)).account_type'), 'adult');
  PERFORM test.assert_like('anon cannot call the RPCs', test.call_as(NULL,'anon','select public.confirm_adult_account()::text'), 'ERROR:%');
END $$;

-- AI chat rule
DO $$ BEGIN
  PERFORM test.assert_like('unconfirmed existing adult cannot store chat messages',
    pg_temp.as_('adultE', format('insert into public.ai_chat_messages(user_id,role,content) values (%L,''user'',''hi'') returning ''x''', pg_temp.u('adultE'))), 'ERROR:%row-level security%');
  PERFORM test.assert_like('existing adult can self-confirm once', pg_temp.as_('adultE','select public.confirm_adult_account()::text'), '20%');
  PERFORM test.assert_eq('confirming twice keeps the first timestamp',
    pg_temp.as_('adultE','select (public.confirm_adult_account() = (select adult_confirmed_at from public.profiles where id=auth.uid()))::text'), 'true');
  PERFORM test.assert_eq('confirmed adult can store chat messages',
    pg_temp.as_('adultE', format('insert into public.ai_chat_messages(user_id,role,content) values (%L,''user'',''hi'') returning ''inserted''', pg_temp.u('adultE'))), 'inserted');
  PERFORM test.assert_eq('confirmed adult can read own history',
    pg_temp.as_('adultE','select count(*)::text from public.ai_chat_messages'), '1');
  PERFORM test.assert_like('cannot write messages for someone else',
    pg_temp.as_('adultE', format('insert into public.ai_chat_messages(user_id,role,content) values (%L,''user'',''x'') returning ''x''', pg_temp.u('adultOK'))), 'ERROR:%row-level security%');
  PERFORM test.assert_like('parent cannot store chat messages',
    pg_temp.as_('parent', format('insert into public.ai_chat_messages(user_id,role,content) values (%L,''user'',''x'') returning ''x''', pg_temp.u('parent'))), 'ERROR:%row-level security%');
  PERFORM test.assert_eq('admin can still review all chat messages',
    pg_temp.as_('adm','select count(*)::text from public.ai_chat_messages'), '1');
END $$;

-- rollback
\i :root/docs/rollbacks/20261205100000_account_setup_and_adult_confirmation.rollback.sql
DO $$ BEGIN
  PERFORM test.assert_eq('rollback: handle_new_user body identical to the repo original',
    (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.handle_new_user()'::regprocedure), '1ae7a33340217fe4e20e186feb4211dd');
  PERFORM test.assert_eq('rollback: single FOR ALL adult policy restored, new ones gone',
    (SELECT string_agg(policyname||':'||cmd, ',' ORDER BY policyname) FROM pg_policies WHERE tablename='ai_chat_messages'),
    'Admins view all chat messages:SELECT,Adults manage own chat messages:ALL');
  PERFORM test.assert_eq('rollback: RPCs removed',
    (to_regprocedure('public.complete_account_setup(text,boolean)') IS NULL AND to_regprocedure('public.confirm_adult_account()') IS NULL)::text, 'true');
  PERFORM test.assert_eq('rollback: data columns kept', (SELECT count(*)::text FROM information_schema.columns WHERE table_name='profiles' AND column_name IN ('account_setup_required','adult_confirmed_at','adult_confirmation_version')), '3');
END $$;
