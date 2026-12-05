-- Tests for 20261205090000_exercise_answer_protection.sql (throwaway DB only).
-- Uses PUBLIC-visibility exercises so it does not depend on the shimmed
-- is_exercise_assigned_to_user() except where stated.
\set QUIET 1
SET client_min_messages = notice;
CREATE TEMP TABLE ids (k text PRIMARY KEY, v uuid); GRANT ALL ON ids TO PUBLIC;
INSERT INTO ids SELECT 'teacher', test.make_user('t@t.local');
INSERT INTO ids SELECT 'admin',   test.make_user('a@t.local');
INSERT INTO ids SELECT 'stu',     test.make_user('s@t.local','{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'stu2',    test.make_user('s2@t.local','{"track":"adults","account_type":"adult"}');
INSERT INTO public.user_roles(user_id, role) SELECT v,'teacher' FROM ids WHERE k='teacher';
INSERT INTO public.user_roles(user_id, role) SELECT v,'admin' FROM ids WHERE k='admin';
CREATE OR REPLACE FUNCTION pg_temp.u(_k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v FROM ids WHERE k=_k $$;

CREATE TEMP TABLE ex (k text PRIMARY KEY, id uuid); GRANT ALL ON ex TO PUBLIC;
WITH ins AS (
  INSERT INTO public.exercises(teacher_id,title,type,content,published,visibility,max_attempts)
  SELECT pg_temp.u('teacher'), t.k, t.type, t.content::jsonb, true, 'public', 10 FROM (VALUES
   ('mcq','mcq','{"questions":[{"question":"Q1","options":["a","b","c"],"correct":1,"explanation":"because"},{"question":"Q2","options":["x","y"],"correct":0}]}'),
   ('tf','true_false','{"questions":[{"statement":"S1","correct":true},{"statement":"S2","correct":false}]}'),
   ('fill','fill_blank','{"questions":[{"text":"The sky is ___ and grass is ___","blanks":["blue","green"]}]}'),
   ('match','matching','{"questions":[{"left":["L0","L1","L2","L3","L4","L5"],"right":["R0","R1","R2","R3","R4","R5"],"correct":[0,1,2,3,4,5]}]}'),
   ('order','ordering','{"questions":[{"correct":["I","like","apples","very","much"]}]}'),
   ('cards','flashcards','{"cards":[{"front":"f","back":"b"}]}')
  ) AS t(k,type,content) RETURNING id, title)
INSERT INTO ex SELECT title, id FROM ins;
CREATE OR REPLACE FUNCTION pg_temp.e(_k text) RETURNS uuid LANGUAGE sql AS $$ SELECT id FROM ex WHERE k=_k $$;

-- ---------- BASELINE: the leak ----------
DO $$ BEGIN
  PERFORM test.assert_like('BASELINE: a student reads the answer key directly today',
    test.call_as(pg_temp.u('stu'),'authenticated', format('select content::text from public.exercises where id=%L', pg_temp.e('mcq'))), '%"correct": 1%');
END $$;
CREATE TEMP TABLE before_fp AS SELECT md5(string_agg(e::text,'|' ORDER BY id)) AS fp FROM public.exercises e;
CREATE TEMP TABLE before_acl AS SELECT md5(string_agg(relname||coalesce(relacl::text,''),'|' ORDER BY relname)) AS fp FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r';

\i :root/supabase/migrations/20261205090000_exercise_answer_protection.sql
\i :root/supabase/migrations/20261205090000_exercise_answer_protection.sql

DO $$ BEGIN
  PERFORM test.assert_eq('migration is idempotent and changes no exercise row',
    (SELECT (md5(string_agg(e::text,'|' ORDER BY id)) = (SELECT fp FROM before_fp))::text FROM public.exercises e), 'true');
  PERFORM test.assert_eq('no table privileges changed',
    (SELECT (md5(string_agg(relname||coalesce(relacl::text,''),'|' ORDER BY relname)) = (SELECT fp FROM before_acl))::text FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'), 'true');

  PERFORM test.assert_eq('student can no longer read exercises directly',
    test.call_as(pg_temp.u('stu'),'authenticated','select count(*)::text from public.exercises'), '0');
  PERFORM test.assert_eq('teacher still reads own exercises WITH answers',
    test.call_as(pg_temp.u('teacher'),'authenticated', format('select (content::text like %L)::text from public.exercises where id=%L','%"correct": 1%', pg_temp.e('mcq'))), 'true');
  PERFORM test.assert_eq('admin still reads all exercises',
    test.call_as(pg_temp.u('admin'),'authenticated','select count(*)::text from public.exercises'), '6');
  PERFORM test.assert_like('anon cannot call list_my_exercises',
    test.call_as(NULL,'anon','select count(*)::text from public.list_my_exercises()'), 'ERROR:%');
  PERFORM test.assert_like('students cannot call the internal sanitiser directly',
    test.call_as(pg_temp.u('stu'),'authenticated', format('select public.exercise_student_content(%L,%L,''mcq'',''{}''::jsonb)::text', pg_temp.e('mcq'), pg_temp.u('stu'))), 'ERROR:%');
  PERFORM test.assert_eq('student lists all 6 accessible exercises',
    test.call_as(pg_temp.u('stu'),'authenticated','select count(*)::text from public.list_my_exercises()'), '6');
END $$;

-- ---------- no answer key anywhere in the payload ----------
DO $$ DECLARE payload text; BEGIN
  payload := test.call_as(pg_temp.u('stu'),'authenticated','select jsonb_agg(content)::text from public.list_my_exercises() where type<>''flashcards''');
  PERFORM test.assert_eq('payload has no "correct" key', (payload LIKE '%"correct"%')::text, 'false');
  PERFORM test.assert_eq('payload has no "blanks" key',  (payload LIKE '%"blanks"%')::text, 'false');
  PERFORM test.assert_eq('payload has no "explanation" key', (payload LIKE '%"explanation"%')::text, 'false');
  PERFORM test.assert_like('fill_blank exposes only a blank count',
    test.call_as(pg_temp.u('stu'),'authenticated', format('select content::text from public.list_my_exercises() where id=%L', pg_temp.e('fill'))), '%"blank_count": 2%');
  PERFORM test.assert_like('flashcards unchanged',
    test.call_as(pg_temp.u('stu'),'authenticated', format('select content::text from public.list_my_exercises() where id=%L', pg_temp.e('cards'))), '%"front": "f"%');
END $$;

-- ---------- grading still works ----------
CREATE OR REPLACE FUNCTION pg_temp.submit(_who text, _ex text, _answers text) RETURNS text LANGUAGE sql AS $$
  SELECT test.call_as(pg_temp.u(_who),'authenticated', format('select score||''/''||max_score from public.submit_exercise(%L::uuid,%L::jsonb,NULL::integer)', pg_temp.e(_ex), _answers)) $$;
DO $$ BEGIN
  PERFORM test.assert_eq('mcq all correct', pg_temp.submit('stu','mcq','{"0":1,"1":0}'), '2/2');
  PERFORM test.assert_eq('mcq all wrong',   pg_temp.submit('stu','mcq','{"0":0,"1":1}'), '0/2');
  PERFORM test.assert_eq('true_false correct', pg_temp.submit('stu','tf','{"0":true,"1":false}'), '2/2');
  PERFORM test.assert_eq('fill_blank correct (case/space insensitive)', pg_temp.submit('stu','fill','{"0":[" Blue ","GREEN"]}'), '1/1');
  PERFORM test.assert_eq('fill_blank wrong', pg_temp.submit('stu','fill','{"0":["red","green"]}'), '0/1');
  PERFORM test.assert_eq('ordering correct', pg_temp.submit('stu','order','{"0":["I","like","apples","very","much"]}'), '1/1');
  PERFORM test.assert_eq('ordering wrong',   pg_temp.submit('stu','order','{"0":["like","I","apples","very","much"]}'), '0/1');
  PERFORM test.assert_eq('flashcards', pg_temp.submit('stu','cards','{}'), '1/1');
END $$;

-- ---------- matching: shuffled for each student, graded through the permutation ----------
DO $$
DECLARE shown jsonb; positions jsonb := '[]'; k int; j int; naive text := '[0,1,2,3,4,5]'; shown2 jsonb;
BEGIN
  shown := test.call_as(pg_temp.u('stu'),'authenticated', format('select (content->''questions''->0->''right'')::text from public.list_my_exercises() where id=%L', pg_temp.e('match')))::jsonb;
  PERFORM test.assert_eq('matching: right column is a permutation of the originals',
    (SELECT string_agg(x,',' ORDER BY x) FROM jsonb_array_elements_text(shown) x), 'R0,R1,R2,R3,R4,R5');
  PERFORM test.assert_eq('matching: right column is NOT in the answer-revealing original order',
    (shown = '["R0","R1","R2","R3","R4","R5"]'::jsonb)::text, 'false');
  FOR k IN 0..5 LOOP
    FOR j IN 0..5 LOOP IF shown->>j = 'R'||k THEN positions := positions || to_jsonb(j); END IF; END LOOP;
  END LOOP;
  PERFORM test.assert_eq('matching: picking the true partner of each item scores full marks',
    pg_temp.submit('stu','match', jsonb_build_object('0', positions)::text), '1/1');
  PERFORM test.assert_eq('matching: naive identity guess (what the old payload leaked) now fails',
    pg_temp.submit('stu','match', format('{"0":%s}', naive)), '0/1');
  PERFORM test.assert_eq('matching: garbage / out-of-range picks score 0 and do not error',
    pg_temp.submit('stu','match','{"0":["x",99,-1,null,2.5,{}]}'), '0/1');
  shown2 := test.call_as(pg_temp.u('stu2'),'authenticated', format('select (content->''questions''->0->''right'')::text from public.list_my_exercises() where id=%L', pg_temp.e('match')))::jsonb;
  PERFORM test.assert_eq('matching: order is stable for the same student across calls',
    (shown = test.call_as(pg_temp.u('stu'),'authenticated', format('select (content->''questions''->0->''right'')::text from public.list_my_exercises() where id=%L', pg_temp.e('match')))::jsonb)::text, 'true');
  RAISE NOTICE 'INFO second student sees order % (differs: %)', shown2, shown2 <> shown;
END $$;

-- ---------- access rules preserved ----------
DO $$ BEGIN
  UPDATE public.exercises SET published=false WHERE id=pg_temp.e('tf');
  UPDATE public.exercises SET visibility='private' WHERE id=pg_temp.e('mcq');
  PERFORM test.assert_eq('unpublished and private-unassigned exercises are not listed',
    test.call_as(pg_temp.u('stu'),'authenticated','select count(*)::text from public.list_my_exercises()'), '4');
  PERFORM test.assert_like('cannot submit an exercise that is not accessible',
    pg_temp.submit('stu','mcq','{"0":1,"1":0}'), 'ERROR:%not assigned%');
END $$;

-- ---------- rollback restores the original behaviour and function body ----------
\i :root/docs/rollbacks/20261205090000_exercise_answer_protection.rollback.sql
DO $$ BEGIN
  PERFORM test.assert_eq('rollback: submit_exercise body identical to the repo original',
    (SELECT md5(prosrc) FROM pg_proc WHERE oid='public.submit_exercise(uuid,jsonb,integer)'::regprocedure), 'c425c45fcd9bda46d6c353464eb45b98');
  PERFORM test.assert_eq('rollback: new functions removed',
    (to_regprocedure('public.list_my_exercises()') IS NULL AND to_regprocedure('public.exercise_match_perm(uuid,uuid,integer,integer)') IS NULL)::text, 'true');
  PERFORM test.assert_eq('rollback: students can read exercises directly again',
    test.call_as(pg_temp.u('stu'),'authenticated','select count(*)::text from public.exercises'), '4');
END $$;
