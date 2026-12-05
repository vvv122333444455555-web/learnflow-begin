\set QUIET 1
SET client_min_messages = notice;
CREATE TEMP TABLE ids (k text PRIMARY KEY, v uuid); GRANT ALL ON ids TO PUBLIC;
INSERT INTO ids SELECT 'parent', test.make_user('p@t.local','{"track":"kids","account_type":"parent"}');
INSERT INTO ids SELECT 'parent2',test.make_user('p2@t.local','{"track":"kids","account_type":"parent"}');
INSERT INTO ids SELECT 'adult',  test.make_user('a@t.local','{"track":"adults","account_type":"adult"}');
INSERT INTO ids SELECT 'teach',  test.make_user('t@t.local');
INSERT INTO ids SELECT 'adm',    test.make_user('m@t.local');
INSERT INTO public.user_roles(user_id, role) SELECT v,'teacher' FROM ids WHERE k='teach';
INSERT INTO public.user_roles(user_id, role) SELECT v,'admin' FROM ids WHERE k='adm';
CREATE OR REPLACE FUNCTION pg_temp.as_(_k text, _sql text) RETURNS text LANGUAGE sql AS $$ SELECT test.call_as((SELECT v FROM ids WHERE k=_k),'authenticated',_sql) $$;
CREATE TEMP TABLE before_fp AS SELECT (SELECT md5(string_agg(p::text,'|' ORDER BY id)) FROM public.profiles p) AS pr, (SELECT md5(string_agg(r::text,'|' ORDER BY id)) FROM public.user_roles r) AS ro;
\i :root/supabase/migrations/20261205110000_kids_activity_progress.sql
\i :root/supabase/migrations/20261205110000_kids_activity_progress.sql
DO $$ BEGIN
  PERFORM test.assert_eq('migration is additive: profiles and roles untouched',
    (SELECT ((SELECT md5(string_agg(p::text,'|' ORDER BY id)) FROM public.profiles p)=pr AND (SELECT md5(string_agg(r::text,'|' ORDER BY id)) FROM public.user_roles r)=ro)::text FROM before_fp), 'true');
  PERFORM test.assert_like('kids account records a result', pg_temp.as_('parent','select (public.record_kids_activity(''unit-1'',1,''l1.a0.flashcards'',3,4)).best_score::text'), '3');
  PERFORM test.assert_eq('best result is kept, attempts counted',
    pg_temp.as_('parent','select (r).best_score||''/''||(r).max_score||'' x''||(r).attempts from (select public.record_kids_activity(''unit-1'',1,''l1.a0.flashcards'',2,4) r) q'), '3/4 x2');
  PERFORM test.assert_eq('a better result replaces it',
    pg_temp.as_('parent','select (r).best_score||''/''||(r).max_score from (select public.record_kids_activity(''unit-1'',1,''l1.a0.flashcards'',4,4) r) q'), '4/4');
  PERFORM test.assert_eq('a changed max_score cannot lower the record (ratio comparison)',
    pg_temp.as_('parent','select (r).best_score||''/''||(r).max_score from (select public.record_kids_activity(''unit-1'',1,''l1.a0.flashcards'',5,10) r) q'), '4/4');
  PERFORM test.assert_eq('learner_id equals the account today',
    (SELECT (learner_id = account_id)::text FROM public.kids_activity_progress LIMIT 1), 'true');
  FOR i IN 1..1 LOOP NULL; END LOOP;
  PERFORM test.assert_like('invalid scores refused', pg_temp.as_('parent','select public.record_kids_activity(''unit-1'',1,''k'',5,4)::text'), 'ERROR:%Invalid score%');
  PERFORM test.assert_like('negative score refused', pg_temp.as_('parent','select public.record_kids_activity(''unit-1'',1,''k'',-1,4)::text'), 'ERROR:%Invalid score%');
  PERFORM test.assert_like('bad key refused', pg_temp.as_('parent','select public.record_kids_activity(''unit-1'',1,''BAD KEY!'',1,4)::text'), 'ERROR:%check constraint%');
  PERFORM test.assert_like('adult accounts cannot write kids progress', pg_temp.as_('adult','select public.record_kids_activity(''unit-1'',1,''k'',1,4)::text'), 'ERROR:%Kids accounts only%');
  PERFORM test.assert_like('teachers refused', pg_temp.as_('teach','select public.record_kids_activity(''unit-1'',1,''k'',1,4)::text'), 'ERROR:%Student accounts only%');
  PERFORM test.assert_like('anon refused', test.call_as(NULL,'anon','select public.record_kids_activity(''unit-1'',1,''k'',1,4)::text'), 'ERROR:%');
  PERFORM test.assert_like('clients cannot insert directly',
    pg_temp.as_('parent', format('insert into public.kids_activity_progress(account_id,learner_id,unit,lesson,activity_key,best_score,max_score) values (%L,%L,''unit-1'',1,''x'',4,4) returning ''x''', (SELECT v FROM ids WHERE k='parent'), (SELECT v FROM ids WHERE k='parent'))), 'ERROR: permission denied%');
  PERFORM test.assert_like('clients cannot update directly', pg_temp.as_('parent','update public.kids_activity_progress set best_score=max_score returning ''x'''), 'ERROR: permission denied%');
  PERFORM test.assert_like('clients cannot delete directly', pg_temp.as_('parent','delete from public.kids_activity_progress returning ''x'''), 'ERROR: permission denied%');
  PERFORM test.assert_eq('own rows visible', pg_temp.as_('parent','select count(*)::text from public.kids_activity_progress'), '1');
  PERFORM test.assert_eq('another account sees none of them', pg_temp.as_('parent2','select count(*)::text from public.kids_activity_progress'), '0');
  PERFORM test.assert_eq('admin can read for support', pg_temp.as_('adm','select count(*)::text from public.kids_activity_progress'), '1');
  PERFORM test.assert_eq('no points were awarded by recording progress', (SELECT points::text FROM public.profiles WHERE id=(SELECT v FROM ids WHERE k='parent')), '0');
END $$;
\i :root/docs/rollbacks/20261205110000_kids_activity_progress.rollback.sql
DO $$ BEGIN PERFORM test.assert_eq('rollback removes table and function',
  (to_regclass('public.kids_activity_progress') IS NULL AND to_regprocedure('public.record_kids_activity(text,integer,text,integer,integer)') IS NULL)::text, 'true'); END $$;
