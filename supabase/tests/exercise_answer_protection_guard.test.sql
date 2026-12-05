-- Guard test for 20261205090000_exercise_answer_protection.sql (throwaway DB only).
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

-- A drifted live submit_exercise must make the migration refuse, leaving everything untouched.
CREATE OR REPLACE FUNCTION public.submit_exercise(_exercise_id uuid,_answers jsonb,_time_taken_seconds integer DEFAULT NULL)
 RETURNS TABLE(score numeric,max_score numeric) LANGUAGE sql AS $$ SELECT 0::numeric, 0::numeric $$;
CREATE TEMP TABLE fp AS SELECT md5(string_agg(policyname,'|' ORDER BY policyname)) AS p FROM pg_policies WHERE tablename='exercises';
\set ON_ERROR_STOP 0
\i :root/supabase/migrations/20261205090000_exercise_answer_protection.sql
\set ON_ERROR_STOP 1
DO $$ BEGIN
  PERFORM test.assert_eq('guard: drifted submit_exercise -> no new function created',
    (to_regprocedure('public.list_my_exercises()') IS NULL AND to_regprocedure('public.exercise_student_content(uuid,uuid,text,jsonb)') IS NULL)::text, 'true');
  PERFORM test.assert_eq('guard: policies unchanged',
    (SELECT (md5(string_agg(policyname,'|' ORDER BY policyname)) = (SELECT p FROM fp))::text FROM pg_policies WHERE tablename='exercises'), 'true');
  PERFORM test.assert_eq('guard: the drifted function is still the one in place (nothing replaced)',
    (SELECT (prosrc LIKE '%SELECT 0::numeric%')::text FROM pg_proc WHERE oid='public.submit_exercise(uuid,jsonb,integer)'::regprocedure), 'true');
END $$;
