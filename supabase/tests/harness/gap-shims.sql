-- HARNESS ONLY. Never run against a real project.
--
-- Two functions are referenced by repo migrations (20260715101211, 20260715102030,
-- drizzle 0000/0001) but NO migration file in the repo creates them, so the repo
-- cannot rebuild the live schema from scratch. They exist in the live database
-- (types.ts lists them) but their real bodies are not in version control.
--
-- These shims only let the local chain load. Approximate bodies; the tests in this
-- folder do not exercise exercise-access RLS.
CREATE OR REPLACE FUNCTION public.is_exercise_owner(_exercise_id uuid, _user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.exercises e WHERE e.id = _exercise_id AND e.teacher_id = _user_id)
$$;

CREATE OR REPLACE FUNCTION public.is_exercise_assigned_to_user(_exercise_id uuid, _user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.exercise_assignments a
    WHERE a.exercise_id = _exercise_id
      AND ( (a.target_type = 'student' AND a.target_id = _user_id)
         OR (a.target_type = 'class' AND EXISTS (
              SELECT 1 FROM public.class_members cm WHERE cm.class_id = a.target_id AND cm.student_id = _user_id)))
  )
$$;
