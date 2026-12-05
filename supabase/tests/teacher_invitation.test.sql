-- Tests for 20261203090000_teacher_invitation_only.sql
-- Runs only in the throwaway local database created by run-local.sh.
\set QUIET 1
SET client_min_messages = notice;

-- ---------- fixtures (before the migration: the repo's CURRENT behaviour) ----------
CREATE TEMP TABLE ids (k text PRIMARY KEY, v uuid);
GRANT ALL ON ids TO PUBLIC;
INSERT INTO ids SELECT 'adm',      test.make_user('adm@t.local');
INSERT INTO ids SELECT 'oldteach', test.make_user('oldteach@t.local');
INSERT INTO ids SELECT 'adultA',   test.make_user('a@t.local',   '{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'adultB',   test.make_user('b@t.local',   '{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'adultC',   test.make_user('c@t.local',   '{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'parentP',  test.make_user('p@t.local',   '{"track":"kids","account_type":"parent"}');
INSERT INTO ids SELECT 'childK',   test.make_user('k@t.local',   '{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'studentS', test.make_user('s@t.local',   '{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'victim',   test.make_user('v@t.local',   '{"track":"adults","account_type":"adult"}');

-- Legacy child account: created as a superuser (the normal signup path rejects 'child').
-- NOTE: in the repo's migration chain profiles.account_type only allows 'adult'/'parent'
-- (no migration ever adds 'child'), although app code and policies reference it. The live
-- database may differ, so this throwaway DB widens the constraint to cover that case.
ALTER TABLE public.profiles DROP CONSTRAINT profiles_account_type_check;
ALTER TABLE public.profiles ADD CONSTRAINT profiles_account_type_check CHECK (account_type IN ('adult','parent','child'));
UPDATE public.profiles SET account_type = 'child', track = 'kids' WHERE id = (SELECT v FROM ids WHERE k='childK');
-- Pre-existing roles (admin, grandfathered teacher, a student-role account).
INSERT INTO public.user_roles(user_id, role) SELECT v, 'admin'   FROM ids WHERE k='adm';
INSERT INTO public.user_roles(user_id, role) SELECT v, 'teacher' FROM ids WHERE k='oldteach';
INSERT INTO public.user_roles(user_id, role) SELECT v, 'student' FROM ids WHERE k='studentS';

CREATE OR REPLACE FUNCTION pg_temp.u(_k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v FROM ids WHERE k=_k $$;

-- ---------- BASELINE: document the vulnerability the migration fixes ----------
DO $$ BEGIN
  PERFORM test.assert_eq('BASELINE: an adult account can self-register as teacher today',
    test.call_as(pg_temp.u('victim'),'authenticated','select ''done'' from (select public.self_register_as_teacher()) x'), 'done');
  PERFORM test.assert_eq('BASELINE: the victim now has the teacher role',
    (SELECT count(*)::text FROM public.user_roles WHERE user_id=pg_temp.u('victim') AND role='teacher'), '1');
END $$;
DO $$ BEGIN
  PERFORM test.assert_like('BASELINE (pre-existing bug): generate_teacher_code(<1 arg>) is ambiguous between two overloads',
    test.call_as(pg_temp.u('adm'),'authenticated','select public.generate_teacher_code(NULL::timestamptz)'), '%is not unique%');
  PERFORM test.assert_like('BASELINE: the explicit 3-arg form works but yields a weak 4-hex-digit code',
    test.call_as(pg_temp.u('adm'),'authenticated','select public.generate_teacher_code(NULL::timestamptz, 1, ''TCH'')'), 'TCH-____');
END $$;
-- reset that account so later tests start clean
DELETE FROM public.user_roles WHERE user_id = (SELECT v FROM ids WHERE k='victim') AND role='teacher';

-- Snapshot of existing roles, to prove the migration changes none of them.
CREATE TEMP TABLE roles_before AS SELECT user_id, role FROM public.user_roles;

-- ---------- apply the migration (twice: must be idempotent) ----------
\i :root/supabase/migrations/20261203090000_teacher_invitation_only.sql
\i :root/supabase/migrations/20261203090000_teacher_invitation_only.sql

DO $$ BEGIN
  PERFORM test.assert_eq('migration changes no existing role row',
    (SELECT count(*)::text FROM (
        (SELECT user_id, role FROM roles_before EXCEPT SELECT user_id, role FROM public.user_roles)
        UNION ALL
        (SELECT user_id, role FROM public.user_roles EXCEPT SELECT user_id, role FROM roles_before)) d), '0');
END $$;

-- ---------- 1. open registration is closed ----------
DO $$ BEGIN
  PERFORM test.assert_like('adult cannot call self_register_as_teacher (no EXECUTE)',
    test.call_as(pg_temp.u('victim'),'authenticated','select public.self_register_as_teacher()::text'), 'ERROR: permission denied%');
  PERFORM test.assert_like('anon cannot call self_register_as_teacher',
    test.call_as(NULL,'anon','select public.self_register_as_teacher()::text'), 'ERROR: permission denied%');
  PERFORM test.assert_eq('victim still has no teacher role',
    (SELECT count(*)::text FROM public.user_roles WHERE user_id=pg_temp.u('victim') AND role='teacher'), '0');
  PERFORM test.assert_like('old unthrottled redeem_teacher_code is no longer callable',
    test.call_as(pg_temp.u('victim'),'authenticated','select public.redeem_teacher_code(''X'')::text'), 'ERROR: permission denied%');
  PERFORM test.assert_like('anon cannot call claim_teacher_invitation',
    test.call_as(NULL,'anon','select public.claim_teacher_invitation(''X'')'), 'ERROR: permission denied%');
END $$;

-- ---------- 2. code generation ----------
DO $$
DECLARE c text; n int; fmt_ok boolean := true; seen text[] := ARRAY[]::text[]; i int;
BEGIN
  FOR i IN 1..40 LOOP
    c := test.call_as(pg_temp.u('adm'),'authenticated','select public.generate_teacher_code(NULL::timestamptz, 1, ''TCH'')');
    IF c !~ '^TCH-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$' THEN fmt_ok := false; END IF;
    seen := seen || c;
  END LOOP;
  PERFORM test.assert_eq('40 generated codes match TCH-XXXX-XXXX-XXXX (48 bits)', fmt_ok::text, 'true');
  SELECT count(DISTINCT x)::int INTO n FROM unnest(seen) x;
  PERFORM test.assert_eq('40 generated codes are all distinct', n::text, '40');
  PERFORM test.assert_like('legacy 1-arg overload still exists and now delegates to the strong generator',
    (SELECT pg_get_functiondef('public.generate_teacher_code(timestamptz)'::regprocedure)), '%generate_teacher_code(_expires_at, 1, ''TN'')%');
  PERFORM test.assert_like('pre-existing ambiguity is unchanged (UI must pass _max_uses to select one overload)',
    test.call_as(pg_temp.u('adm'),'authenticated','select public.generate_teacher_code(NULL::timestamptz)'), '%is not unique%');
  PERFORM test.assert_eq('non-admin cannot generate codes',
    test.call_as(pg_temp.u('adultA'),'authenticated','select public.generate_teacher_code(NULL::timestamptz, 1, ''TCH'')'), 'ERROR: Admin only');
END $$;

-- helper: mint a code as admin and return it
CREATE OR REPLACE FUNCTION pg_temp.mint(_max int DEFAULT 1, _exp timestamptz DEFAULT NULL) RETURNS text LANGUAGE sql AS $$
  SELECT test.call_as((SELECT v FROM ids WHERE k='adm'),'authenticated',
    format('select public.generate_teacher_code(%L::timestamptz, %s, ''TCH'')', _exp, _max)) $$;

-- ---------- 3. successful claim ----------
DO $$
DECLARE v_code text := pg_temp.mint(); r text;
BEGIN
  r := test.call_as(pg_temp.u('adultA'),'authenticated', format('select public.claim_teacher_invitation(%L)', v_code));
  PERFORM test.assert_eq('valid code: adult becomes teacher', r, 'ok');
  PERFORM test.assert_eq('teacher role row created',
    (SELECT count(*)::text FROM public.user_roles WHERE user_id=pg_temp.u('adultA') AND role='teacher'), '1');
  PERFORM test.assert_eq('code use_count incremented and used_by recorded',
    (SELECT use_count::text || ':' || (used_by = pg_temp.u('adultA'))::text FROM public.teacher_codes WHERE teacher_codes.code = v_code), '1:true');
  PERFORM test.assert_eq('single-use code cannot be claimed by a second account',
    test.call_as(pg_temp.u('adultB'),'authenticated', format('select public.claim_teacher_invitation(%L)', v_code)), 'invalid');
  PERFORM test.assert_eq('second account got no role',
    (SELECT count(*)::text FROM public.user_roles WHERE user_id=pg_temp.u('adultB') AND role='teacher'), '0');
  PERFORM test.assert_eq('lowercase and padded code still works (normalised) for a multi-use code',
    test.call_as(pg_temp.u('adultC'),'authenticated',
      format('select public.claim_teacher_invitation(%L)', '  ' || lower(pg_temp.mint(3)) || '  ')), 'ok');
END $$;

-- ---------- 4. invalid / expired / revoked / inactive codes look identical ----------
DELETE FROM public.teacher_code_attempts;  -- adultB already logged one failure in section 3
DO $$
DECLARE expired text; revoked text; inactive text; r1 text; r2 text; r3 text; r4 text; r5 text;
BEGIN
  expired := pg_temp.mint(1, now() + interval '1 day');
  UPDATE public.teacher_codes SET expires_at = now() - interval '1 minute' WHERE code = expired;
  revoked := pg_temp.mint();
  PERFORM test.call_as(pg_temp.u('adm'),'authenticated', format('select public.revoke_teacher_code(%L)::text', revoked));
  inactive := pg_temp.mint();
  UPDATE public.teacher_codes SET active = false WHERE code = inactive;

  r1 := test.call_as(pg_temp.u('adultB'),'authenticated', format('select public.claim_teacher_invitation(%L)', expired));
  r2 := test.call_as(pg_temp.u('adultB'),'authenticated', format('select public.claim_teacher_invitation(%L)', revoked));
  r3 := test.call_as(pg_temp.u('adultB'),'authenticated', format('select public.claim_teacher_invitation(%L)', inactive));
  r4 := test.call_as(pg_temp.u('adultB'),'authenticated', 'select public.claim_teacher_invitation(''TCH-0000-0000-0000'')');
  r5 := test.call_as(pg_temp.u('adultB'),'authenticated', 'select public.claim_teacher_invitation('''')');
  PERFORM test.assert_eq('expired code -> invalid',  r1, 'invalid');
  PERFORM test.assert_eq('revoked code -> invalid',  r2, 'invalid');
  PERFORM test.assert_eq('inactive code -> invalid', r3, 'invalid');
  PERFORM test.assert_eq('unknown code -> invalid (same answer, no probing)', r4, 'invalid');
  PERFORM test.assert_eq('empty code -> invalid', r5, 'invalid');
  PERFORM test.assert_eq('adultB still not a teacher',
    (SELECT count(*)::text FROM public.user_roles WHERE user_id=pg_temp.u('adultB') AND role='teacher'), '0');
  PERFORM test.assert_eq('failed attempts PERSIST (not rolled back by the status return)',
    (SELECT count(*)::text FROM public.teacher_code_attempts WHERE user_id=pg_temp.u('adultB') AND NOT succeeded), '5');
END $$;
-- adultB used 6 attempts above (5 allowed per hour => already throttled). Clear for the next section.
DELETE FROM public.teacher_code_attempts;

-- ---------- 5. eligibility ----------
DO $$
DECLARE v_code text := pg_temp.mint();
BEGIN
  PERFORM test.assert_eq('parent account cannot become teacher',
    test.call_as(pg_temp.u('parentP'),'authenticated', format('select public.claim_teacher_invitation(%L)', v_code)), 'not_eligible');
  PERFORM test.assert_eq('legacy child account cannot become teacher',
    test.call_as(pg_temp.u('childK'),'authenticated', format('select public.claim_teacher_invitation(%L)', v_code)), 'not_eligible');
  PERFORM test.assert_eq('student-role account cannot become teacher',
    test.call_as(pg_temp.u('studentS'),'authenticated', format('select public.claim_teacher_invitation(%L)', v_code)), 'not_eligible');
  PERFORM test.assert_eq('ineligible attempts did NOT consume the code',
    (SELECT use_count::text FROM public.teacher_codes WHERE teacher_codes.code = v_code), '0');
  PERFORM test.assert_eq('existing teacher: already_teacher, nothing consumed',
    test.call_as(pg_temp.u('oldteach'),'authenticated', format('select public.claim_teacher_invitation(%L)', v_code)), 'already_teacher');
  PERFORM test.assert_eq('code still unused after the existing teacher call',
    (SELECT use_count::text FROM public.teacher_codes WHERE teacher_codes.code = v_code), '0');
END $$;

-- ---------- 6. throttling: per user ----------
DO $$
DECLARE good text := pg_temp.mint(); i int; r text;
BEGIN
  FOR i IN 1..5 LOOP
    r := test.call_as(pg_temp.u('adultB'),'authenticated', 'select public.claim_teacher_invitation(''TCH-1111-2222-3333'')');
    IF r <> 'invalid' THEN RAISE EXCEPTION 'FAIL: attempt % returned %', i, r; END IF;
  END LOOP;
  PERFORM test.assert_eq('5 wrong guesses are answered normally', r, 'invalid');
  -- 6th try uses a perfectly valid code: must be refused
  PERFORM test.assert_eq('6th attempt with a VALID code is throttled',
    test.call_as(pg_temp.u('adultB'),'authenticated', format('select public.claim_teacher_invitation(%L)', good)), 'throttled');
  PERFORM test.assert_eq('throttled user did not get the role',
    (SELECT count(*)::text FROM public.user_roles WHERE user_id=pg_temp.u('adultB') AND role='teacher'), '0');
  PERFORM test.assert_eq('valid code left unused by throttled user',
    (SELECT use_count::text FROM public.teacher_codes WHERE teacher_codes.code = good), '0');
  -- "new session": a fresh call with different token claims for the same user id
  PERFORM set_config('request.jwt.claim.session_id', 'a-brand-new-session', true);
  PERFORM test.assert_eq('a new session/token for the same user stays throttled',
    test.call_as(pg_temp.u('adultB'),'authenticated', format('select public.claim_teacher_invitation(%L)', good)), 'throttled');
  PERFORM test.assert_eq('throttled calls are not logged (lock expires with the window)',
    (SELECT count(*)::text FROM public.teacher_code_attempts WHERE user_id=pg_temp.u('adultB')), '5');
  -- the window expires -> user can claim again
  UPDATE public.teacher_code_attempts SET attempted_at = now() - interval '2 hours';
  PERFORM test.assert_eq('after the window passes the valid code works',
    test.call_as(pg_temp.u('adultB'),'authenticated', format('select public.claim_teacher_invitation(%L)', good)), 'ok');
END $$;

-- ---------- 7. throttling: no global block, per-user daily cap ----------
DELETE FROM public.teacher_code_attempts;
DO $$
DECLARE good text := pg_temp.mint(); u uuid; i int; j int; r text; fresh uuid;
BEGIN
  -- Abuse scenario: 12 accounts burn 5 failures each (60 failures in the hour)
  FOR i IN 1..12 LOOP
    u := test.make_user('bulk' || i || '@t.local', '{"track":"adults","account_type":"adult"}');
    FOR j IN 1..5 LOOP
      r := test.call_as(u,'authenticated', 'select public.claim_teacher_invitation(''TCH-AAAA-BBBB-CCCC'')');
      IF r <> 'invalid' THEN RAISE EXCEPTION 'FAIL: bulk % attempt % returned %', i, j, r; END IF;
    END LOOP;
  END LOOP;
  PERFORM test.assert_eq('60 abusive failures over 12 accounts are logged',
    (SELECT count(*)::text FROM public.teacher_code_attempts WHERE NOT succeeded), '60');
  fresh := test.make_user('fresh@t.local', '{"track":"adults","account_type":"adult"}');
  PERFORM test.assert_eq('NO global block: a genuine new teacher is NOT locked out by that abuse',
    test.call_as(fresh,'authenticated', format('select public.claim_teacher_invitation(%L)', good)), 'ok');

  -- daily cap: failures spread over the day, each hour under 5, still stop at 15
  DELETE FROM public.teacher_code_attempts;
  u := test.make_user('slow@t.local', '{"track":"adults","account_type":"adult"}');
  FOR i IN 0..14 LOOP
    INSERT INTO public.teacher_code_attempts(user_id, succeeded, attempted_at)
    VALUES (u, false, now() - make_interval(mins => 70 + i * 60 / 3 * 1) );
  END LOOP;
  -- rows are >1h old (hourly cap not hit) but within 24h (daily count = 15)
  PERFORM test.assert_eq('daily cap: 15 failures in 24h -> throttled even with a valid code',
    test.call_as(u,'authenticated', format('select public.claim_teacher_invitation(%L)', pg_temp.mint())), 'throttled');
  UPDATE public.teacher_code_attempts SET attempted_at = now() - interval '25 hours';
  PERFORM test.assert_eq('daily cap clears after 24h',
    test.call_as(u,'authenticated', format('select public.claim_teacher_invitation(%L)', pg_temp.mint())), 'ok');
END $$;

-- ---------- 8. the attempt log is not reachable by clients ----------
DO $$ BEGIN
  PERFORM test.assert_like('authenticated cannot read teacher_code_attempts',
    test.call_as(pg_temp.u('adultA'),'authenticated','select count(*)::text from public.teacher_code_attempts'), 'ERROR: permission denied%');
  PERFORM test.assert_like('authenticated cannot insert into teacher_code_attempts',
    test.call_as(pg_temp.u('adultA'),'authenticated',
      format('insert into public.teacher_code_attempts(user_id, succeeded) values (%L, true) returning ''x''', pg_temp.u('adultA'))), 'ERROR: permission denied%');
  PERFORM test.assert_like('anon cannot read teacher_code_attempts',
    test.call_as(NULL,'anon','select count(*)::text from public.teacher_code_attempts'), 'ERROR: permission denied%');
  PERFORM test.assert_eq('RLS is enabled on teacher_code_attempts',
    (SELECT relrowsecurity::text FROM pg_class WHERE oid='public.teacher_code_attempts'::regclass), 'true');
END $$;

-- ---------- 9. existing teacher keeps working under RLS ----------
DO $$ BEGIN
  PERFORM test.assert_eq('grandfathered teacher still passes has_role',
    test.call_as(pg_temp.u('oldteach'),'authenticated', format('select public.has_role(%L, ''teacher'')::text', pg_temp.u('oldteach'))), 'true');
  PERFORM test.assert_eq('grandfathered teacher can still create an exercise (RLS)',
    test.call_as(pg_temp.u('oldteach'),'authenticated',
      format('insert into public.exercises(teacher_id,title,type) values (%L,''t'',''mcq'') returning ''created''', pg_temp.u('oldteach'))), 'created');
  PERFORM test.assert_eq('a non-teacher still cannot create an exercise (RLS)',
    (test.call_as(pg_temp.u('victim'),'authenticated',
      format('insert into public.exercises(teacher_id,title,type) values (%L,''t'',''mcq'') returning ''created''', pg_temp.u('victim'))) LIKE 'ERROR:%')::text, 'true');
END $$;

-- ---------- 10. final sanity: grants on the functions ----------
DO $$ BEGIN
  PERFORM test.assert_eq('privileges: claim=anon:f auth:t',
    (SELECT has_function_privilege('anon','public.claim_teacher_invitation(text)','EXECUTE')::text || ':' ||
            has_function_privilege('authenticated','public.claim_teacher_invitation(text)','EXECUTE')::text), 'false:true');
  PERFORM test.assert_eq('privileges: self_register=anon:f auth:f',
    (SELECT has_function_privilege('anon','public.self_register_as_teacher()','EXECUTE')::text || ':' ||
            has_function_privilege('authenticated','public.self_register_as_teacher()','EXECUTE')::text), 'false:false');
  PERFORM test.assert_eq('privileges: redeem=anon:f auth:f',
    (SELECT has_function_privilege('anon','public.redeem_teacher_code(text)','EXECUTE')::text || ':' ||
            has_function_privilege('authenticated','public.redeem_teacher_code(text)','EXECUTE')::text), 'false:false');
END $$;
