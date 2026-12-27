CREATE TABLE public.course_units (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), course_id uuid NOT NULL REFERENCES public.courses(id), number integer NOT NULL,
 title text NOT NULL, description text NOT NULL DEFAULT '', UNIQUE(course_id,number,title)
);
GRANT SELECT ON public.course_units TO authenticated; GRANT ALL ON public.course_units TO service_role;
ALTER TABLE public.course_units ENABLE ROW LEVEL SECURITY;
CREATE POLICY unit_read ON public.course_units FOR SELECT TO authenticated USING (true);
CREATE INDEX course_units_course_idx ON public.course_units(course_id);

CREATE TABLE public.unit_lessons (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), unit_id uuid NOT NULL REFERENCES public.course_units(id), position integer NOT NULL,
 title text NOT NULL, content jsonb NOT NULL DEFAULT '{}', UNIQUE(unit_id,position)
);
GRANT SELECT ON public.unit_lessons TO authenticated; GRANT ALL ON public.unit_lessons TO service_role;
ALTER TABLE public.unit_lessons ENABLE ROW LEVEL SECURITY;
CREATE POLICY lesson_read ON public.unit_lessons FOR SELECT TO authenticated USING (
 (select public.has_role((select auth.uid()),'admin')) OR (select public.has_role((select auth.uid()),'teacher')) OR
 unit_id IN (SELECT u.id FROM public.course_units u JOIN public.enrollments e ON e.course_id=u.course_id WHERE e.user_id=(select auth.uid()))
);
CREATE INDEX unit_lessons_unit_idx ON public.unit_lessons(unit_id);
ALTER TABLE public.exercises ADD COLUMN unit_lesson_id uuid REFERENCES public.unit_lessons(id);
CREATE INDEX exercises_unit_lesson_idx ON public.exercises(unit_lesson_id);
CREATE POLICY curated_unit_read ON public.exercises FOR SELECT TO authenticated USING (
 unit_lesson_id IS NOT NULL AND ((select public.has_role((select auth.uid()),'teacher')) OR
 unit_lesson_id IN (SELECT l.id FROM public.unit_lessons l JOIN public.course_units u ON u.id=l.unit_id JOIN public.enrollments e ON e.course_id=u.course_id WHERE e.user_id=(select auth.uid())))
);
CREATE POLICY unit_exercise_restriction ON public.exercises AS RESTRICTIVE FOR SELECT TO authenticated USING (
 unit_lesson_id IS NULL OR (select public.has_role((select auth.uid()),'admin')) OR (select public.has_role((select auth.uid()),'teacher')) OR
 unit_lesson_id IN (SELECT l.id FROM public.unit_lessons l JOIN public.course_units u ON u.id=l.unit_id JOIN public.enrollments e ON e.course_id=u.course_id WHERE e.user_id=(select auth.uid()))
);

CREATE TABLE public.unit_answer_keys (
 exercise_id uuid PRIMARY KEY REFERENCES public.exercises(id), questions jsonb NOT NULL
);
GRANT SELECT ON public.unit_answer_keys TO authenticated; GRANT ALL ON public.unit_answer_keys TO service_role;
ALTER TABLE public.unit_answer_keys ENABLE ROW LEVEL SECURITY;
CREATE POLICY keys_staff_only ON public.unit_answer_keys FOR SELECT TO authenticated USING (
 (select public.has_role((select auth.uid()),'admin')) OR (select public.has_role((select auth.uid()),'teacher'))
);
CREATE TABLE public.unit_teacher_resources (
 unit_id uuid PRIMARY KEY REFERENCES public.course_units(id), guide text NOT NULL, answer_key text NOT NULL
);
GRANT SELECT ON public.unit_teacher_resources TO authenticated; GRANT ALL ON public.unit_teacher_resources TO service_role;
ALTER TABLE public.unit_teacher_resources ENABLE ROW LEVEL SECURITY;
CREATE POLICY resources_staff_only ON public.unit_teacher_resources FOR SELECT TO authenticated USING (
 (select public.has_role((select auth.uid()),'admin')) OR (select public.has_role((select auth.uid()),'teacher'))
);
CREATE TABLE public.unit_lesson_progress (
 student_id uuid NOT NULL, lesson_id uuid NOT NULL REFERENCES public.unit_lessons(id), completed_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(student_id,lesson_id)
);
GRANT SELECT ON public.unit_lesson_progress TO authenticated; GRANT ALL ON public.unit_lesson_progress TO service_role;
ALTER TABLE public.unit_lesson_progress ENABLE ROW LEVEL SECURITY;
CREATE POLICY progress_read ON public.unit_lesson_progress FOR SELECT TO authenticated USING (
 student_id=(select auth.uid()) OR (select public.has_role((select auth.uid()),'admin')) OR
 (public.has_role((select auth.uid()),'teacher') AND public.is_authorized_student(student_id)) OR public.is_linked_parent(student_id)
);
CREATE INDEX unit_lesson_progress_lesson_idx ON public.unit_lesson_progress(lesson_id);
CREATE TABLE public.unit_writing (
 student_id uuid NOT NULL, lesson_id uuid NOT NULL REFERENCES public.unit_lessons(id), body text NOT NULL DEFAULT '', feedback text NOT NULL DEFAULT '', updated_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(student_id,lesson_id)
);
GRANT SELECT ON public.unit_writing TO authenticated; GRANT ALL ON public.unit_writing TO service_role;
ALTER TABLE public.unit_writing ENABLE ROW LEVEL SECURITY;
CREATE POLICY writing_read ON public.unit_writing FOR SELECT TO authenticated USING (
 student_id=(select auth.uid()) OR (select public.has_role((select auth.uid()),'admin')) OR
 (public.has_role((select auth.uid()),'teacher') AND public.is_authorized_student(student_id)) OR public.is_linked_parent(student_id)
);
CREATE INDEX unit_writing_lesson_idx ON public.unit_writing(lesson_id);

CREATE FUNCTION public.unit_student_access(_lesson_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
 SELECT auth.uid() IS NOT NULL AND NOT public.has_role(auth.uid(),'admin') AND NOT public.has_role(auth.uid(),'teacher') AND EXISTS (
 SELECT 1 FROM public.unit_lessons l JOIN public.course_units u ON u.id=l.unit_id JOIN public.enrollments e ON e.course_id=u.course_id WHERE l.id=_lesson_id AND e.user_id=auth.uid());
$$;
REVOKE ALL ON FUNCTION public.unit_student_access(uuid) FROM public,anon; GRANT EXECUTE ON FUNCTION public.unit_student_access(uuid) TO authenticated;

CREATE FUNCTION public.unit_submission_guard() RETURNS trigger LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM public.exercises WHERE id=NEW.exercise_id AND unit_lesson_id IS NOT NULL)
 AND current_setting('app.unit_exercise',true) IS DISTINCT FROM NEW.exercise_id::text THEN RAISE EXCEPTION 'Use the unit submission action'; END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.unit_submission_guard() FROM public,anon,authenticated;
CREATE TRIGGER unit_submission_guard BEFORE INSERT ON public.exercise_submissions FOR EACH ROW EXECUTE FUNCTION public.unit_submission_guard();

CREATE FUNCTION public.submit_unit_exercise(_exercise_id uuid,_answers jsonb) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE ex public.exercises; keys jsonb; q jsonb; a jsonb; i integer:=0; points integer:=0; tries integer; ok boolean; feedback jsonb:='[]'; submitted uuid;
BEGIN
 SELECT * INTO ex FROM public.exercises WHERE id=_exercise_id;
 IF NOT FOUND OR ex.unit_lesson_id IS NULL OR NOT ex.published OR NOT public.unit_student_access(ex.unit_lesson_id) THEN RAISE EXCEPTION 'Enrolled student access required'; END IF;
 IF _answers IS NULL OR jsonb_typeof(_answers)<>'object' OR octet_length(_answers::text)>20000 THEN RAISE EXCEPTION 'Invalid answers'; END IF;
 PERFORM pg_advisory_xact_lock(hashtext(auth.uid()::text),hashtext(_exercise_id::text));
 SELECT count(*) INTO tries FROM public.exercise_submissions WHERE exercise_id=_exercise_id AND student_id=auth.uid();
 IF tries>=ex.max_attempts THEN RAISE EXCEPTION 'No attempts left'; END IF;
 SELECT questions INTO keys FROM public.unit_answer_keys WHERE exercise_id=_exercise_id;
 IF keys IS NULL OR jsonb_array_length(keys)=0 THEN RAISE EXCEPTION 'Missing assessment key'; END IF;
 FOR q IN SELECT * FROM jsonb_array_elements(keys) LOOP
  a:=_answers->i::text; ok:=false;
  IF ex.type='fill_blank' THEN
   ok:=lower(trim(coalesce(a->>0,'')))=lower(trim(q->>'answer'));
  ELSE ok:=a IS NOT NULL AND a=q->'answer'; END IF;
  IF ok THEN points:=points+1; END IF;
  feedback:=feedback||jsonb_build_array(jsonb_build_object('question',i,'correct',ok,'explanation',q->>'explanation'));
  i:=i+1;
 END LOOP;
 PERFORM set_config('app.unit_exercise',_exercise_id::text,true);
 INSERT INTO public.exercise_submissions(exercise_id,student_id,answers,score,max_score,attempt_number)
 VALUES(_exercise_id,auth.uid(),_answers,points,i,tries+1) RETURNING id INTO submitted;
 PERFORM set_config('app.unit_exercise','',true);
 RETURN jsonb_build_object('submission_id',submitted,'score',points,'max_score',i,'feedback',feedback,'attempt',tries+1);
END $$;
REVOKE ALL ON FUNCTION public.submit_unit_exercise(uuid,jsonb) FROM public,anon; GRANT EXECUTE ON FUNCTION public.submit_unit_exercise(uuid,jsonb) TO authenticated;

CREATE FUNCTION public.complete_unit_lesson(_lesson_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE l public.unit_lessons;
BEGIN
 IF NOT public.unit_student_access(_lesson_id) THEN RAISE EXCEPTION 'Enrolled student access required'; END IF;
 SELECT * INTO l FROM public.unit_lessons WHERE id=_lesson_id;
 PERFORM pg_advisory_xact_lock(hashtext(auth.uid()::text),hashtext(l.unit_id::text));
 IF EXISTS(SELECT 1 FROM public.unit_lessons prior WHERE prior.unit_id=l.unit_id AND prior.position<l.position AND NOT EXISTS(SELECT 1 FROM public.unit_lesson_progress p WHERE p.lesson_id=prior.id AND p.student_id=auth.uid())) THEN RAISE EXCEPTION 'Complete the previous lessons first'; END IF;
 IF EXISTS(SELECT 1 FROM public.exercises e WHERE e.unit_lesson_id=_lesson_id AND e.published AND NOT EXISTS(SELECT 1 FROM public.exercise_submissions s WHERE s.exercise_id=e.id AND s.student_id=auth.uid())) THEN RAISE EXCEPTION 'Submit each activity first'; END IF;
 INSERT INTO public.unit_lesson_progress(student_id,lesson_id) VALUES(auth.uid(),_lesson_id) ON CONFLICT DO NOTHING;
END $$;
REVOKE ALL ON FUNCTION public.complete_unit_lesson(uuid) FROM public,anon; GRANT EXECUTE ON FUNCTION public.complete_unit_lesson(uuid) TO authenticated;

CREATE FUNCTION public.save_unit_writing(_lesson_id uuid,_body text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF NOT public.unit_student_access(_lesson_id) OR _body IS NULL OR length(_body)>5000 THEN RAISE EXCEPTION 'Invalid writing or access'; END IF;
 INSERT INTO public.unit_writing(student_id,lesson_id,body) VALUES(auth.uid(),_lesson_id,_body)
 ON CONFLICT(student_id,lesson_id) DO UPDATE SET body=excluded.body,feedback='',updated_at=now();
END $$;
REVOKE ALL ON FUNCTION public.save_unit_writing(uuid,text) FROM public,anon; GRANT EXECUTE ON FUNCTION public.save_unit_writing(uuid,text) TO authenticated;
CREATE FUNCTION public.review_unit_writing(_student_id uuid,_lesson_id uuid,_feedback text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT (public.has_role(auth.uid(),'admin') OR (public.has_role(auth.uid(),'teacher') AND public.is_authorized_student(_student_id))) OR _feedback IS NULL OR length(_feedback)>5000 THEN RAISE EXCEPTION 'Staff access required'; END IF;
 UPDATE public.unit_writing SET feedback=_feedback,updated_at=now() WHERE student_id=_student_id AND lesson_id=_lesson_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Writing not found'; END IF;
END $$;
REVOKE ALL ON FUNCTION public.review_unit_writing(uuid,uuid,text) FROM public,anon; GRANT EXECUTE ON FUNCTION public.review_unit_writing(uuid,uuid,text) TO authenticated;
