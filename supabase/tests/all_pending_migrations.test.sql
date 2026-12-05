-- All three pending migrations together (new-timestamp order) must apply cleanly and not interfere.
\set QUIET 1
SET client_min_messages = notice;
\i :root/supabase/migrations/20261203090000_teacher_invitation_only.sql
\i :root/supabase/migrations/20261205090000_exercise_answer_protection.sql
\i :root/supabase/migrations/20261205100000_account_setup_and_adult_confirmation.sql
DO $$
DECLARE a uuid := test.make_user('adm@t.local'); g uuid := test.make_user('g@t.local','{"name":"G"}'); c text;
BEGIN
  INSERT INTO public.user_roles(user_id, role) VALUES (a,'admin');
  c := test.call_as(a,'authenticated','select public.generate_teacher_code(NULL::timestamptz, 1, ''TCH'')');
  PERFORM test.assert_like('together: admin issues a strong invitation code', c, 'TCH-____-____-____');
  PERFORM test.assert_eq('together: OAuth user must complete setup, then is not eligible for teacher while pending kids/parent choice absent',
    (SELECT account_setup_required::text FROM public.profiles WHERE id=g), 'true');
  PERFORM test.assert_eq('together: pending OAuth adult can still claim a valid invitation (setup flag is ignored for teachers)',
    test.call_as(g,'authenticated', format('select public.claim_teacher_invitation(%L)', c)), 'ok');
  PERFORM test.assert_eq('together: ...and teachers are exempt from the chooser',
    test.call_as(g,'authenticated','select (public.complete_account_setup(''adult'', true)).id::text IS NULL'), 'ERROR: Not a student account');
  PERFORM test.assert_eq('together: all new functions present',
    (to_regprocedure('public.list_my_exercises()') IS NOT NULL AND to_regprocedure('public.claim_teacher_invitation(text)') IS NOT NULL AND to_regprocedure('public.confirm_adult_account()') IS NOT NULL)::text, 'true');
END $$;
