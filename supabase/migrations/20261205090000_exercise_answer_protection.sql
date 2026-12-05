-- =============================================================================
-- Exercise answer protection (NOT applied to any database by this change).
--
-- Problem: students read public.exercises directly, so the browser receives
-- every answer key (mcq/true_false/matching/ordering `correct`, fill_blank
-- `blanks`). For matching, `right[i]` also lines up with `left[i]`, so even the
-- column order gives the answers away.
--
-- Fix:
--  * New list_my_exercises() returns the same rows students could see before
--    (published AND can_student_access_exercise) with answer keys removed.
--  * matching: the right column is shuffled per (exercise, student, question), and
--    submit_exercise() maps the student's picks back before grading.
--  * ordering: `words` is a hash-ordered word bank; `correct` is not sent.
--  * fill_blank: `blanks` is replaced by `blank_count`.
--  * The direct student SELECT policy on exercises is dropped. Teachers and admins
--    keep their own policies.
--
-- DEPLOY ORDER: ship the app first (it falls back to the old direct read if the
-- RPC does not exist yet), then apply this migration.
--
-- Safety: HARD-FAILS (changes nothing) unless the live submit_exercise(uuid,jsonb,
-- integer) body is byte-identical to the one in drizzle/migrations/0000 and the
-- objects it relies on exist.
-- Rollback: docs/rollbacks/20261205090000_exercise_answer_protection.rollback.sql
-- =============================================================================
BEGIN;

DO $$
DECLARE missing text[] := ARRAY[]::text[]; src_md5 text;
BEGIN
  IF to_regclass('public.exercises') IS NULL THEN missing := missing || 'table exercises'; END IF;
  IF to_regclass('public.exercise_submissions') IS NULL THEN missing := missing || 'table exercise_submissions'; END IF;
  IF to_regprocedure('public.can_student_access_exercise(uuid,uuid)') IS NULL THEN missing := missing || 'can_student_access_exercise(uuid,uuid)'; END IF;
  IF to_regprocedure('public.submit_exercise(uuid,jsonb,integer)') IS NULL THEN missing := missing || 'submit_exercise(uuid,jsonb,integer)'; END IF;
  IF array_length(missing,1) IS NOT NULL THEN
    RAISE EXCEPTION 'Refusing to apply: missing %', array_to_string(missing, ', ');
  END IF;
  SELECT md5(prosrc) INTO src_md5 FROM pg_proc WHERE oid = 'public.submit_exercise(uuid,jsonb,integer)'::regprocedure;
  -- c425... = repo original (drizzle 0000); 90892... = this migration's own version (allows re-running).
  IF src_md5 NOT IN ('c425c45fcd9bda46d6c353464eb45b98', '90892f22493aaedb067a77dc08d71b5f') THEN
    RAISE EXCEPTION 'Refusing to apply: live submit_exercise differs from the repo version (md5 %). Review it before replacing.', src_md5;
  END IF;
END $$;

-- Deterministic per-student permutation: position j of the shown list holds original index p[j].
CREATE OR REPLACE FUNCTION public.exercise_match_perm(_exercise_id uuid, _user_id uuid, _q integer, _n integer)
RETURNS integer[] LANGUAGE sql IMMUTABLE SET search_path = public AS $$
  SELECT COALESCE(array_agg(i ORDER BY md5(_exercise_id::text || _user_id::text || _q::text || i::text)), ARRAY[]::integer[])
  FROM generate_series(0, GREATEST(_n, 0) - 1) AS i
$$;

CREATE OR REPLACE FUNCTION public.exercise_student_content(_exercise_id uuid, _user_id uuid, _type text, _content jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path = public AS $$
DECLARE q jsonb; out_q jsonb := '[]'::jsonb; qi integer := 0; p integer[]; n integer; shuffled jsonb; words jsonb;
BEGIN
  IF _type NOT IN ('mcq','true_false','fill_blank','matching','ordering') THEN RETURN _content; END IF;
  IF jsonb_typeof(_content->'questions') IS DISTINCT FROM 'array' THEN RETURN _content; END IF;
  FOR q IN SELECT value FROM jsonb_array_elements(_content->'questions') LOOP
    IF _type IN ('mcq','true_false') THEN
      q := q - 'correct' - 'explanation';
    ELSIF _type = 'fill_blank' THEN
      q := (q - 'blanks' - 'explanation') || jsonb_build_object('blank_count', COALESCE(jsonb_array_length(q->'blanks'), 0));
    ELSIF _type = 'matching' THEN
      IF jsonb_typeof(q->'right') = 'array' THEN
        n := jsonb_array_length(q->'right');
        p := public.exercise_match_perm(_exercise_id, _user_id, qi, n);
        SELECT COALESCE(jsonb_agg(q->'right'->(idx) ORDER BY ord), '[]'::jsonb) INTO shuffled
          FROM unnest(p) WITH ORDINALITY AS t(idx, ord);
        q := (q - 'correct' - 'explanation') || jsonb_build_object('right', shuffled);
      ELSE
        q := q - 'correct' - 'explanation';
      END IF;
    ELSIF _type = 'ordering' THEN
      SELECT COALESCE(jsonb_agg(to_jsonb(w) ORDER BY md5(_exercise_id::text || qi::text || ord::text || w)), '[]'::jsonb) INTO words
        FROM jsonb_array_elements_text(COALESCE(q->'correct', '[]'::jsonb)) WITH ORDINALITY AS t(w, ord);
      q := (q - 'correct' - 'explanation') || jsonb_build_object('words', words);
    END IF;
    out_q := out_q || jsonb_build_array(q);
    qi := qi + 1;
  END LOOP;
  RETURN _content || jsonb_build_object('questions', out_q);
END $$;
REVOKE ALL ON FUNCTION public.exercise_match_perm(uuid,uuid,integer,integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.exercise_student_content(uuid,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.list_my_exercises()
RETURNS TABLE(id uuid, title text, type text, content jsonb, video_url text, target_language text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  RETURN QUERY
    SELECT e.id, e.title, e.type,
           public.exercise_student_content(e.id, auth.uid(), e.type, e.content),
           e.video_url, e.target_language
      FROM public.exercises e
     WHERE e.published AND public.can_student_access_exercise(e.id, auth.uid())
     ORDER BY e.created_at DESC;
END $$;
REVOKE ALL ON FUNCTION public.list_my_exercises() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_my_exercises() TO authenticated;

-- submit_exercise(uuid,jsonb,integer): identical to drizzle 0000 EXCEPT the matching branch,
-- which maps the student's picks (positions in the shuffled right column) back to original indices.
CREATE OR REPLACE FUNCTION public.submit_exercise(_exercise_id uuid, _answers jsonb, _time_taken_seconds integer DEFAULT NULL)
 RETURNS TABLE(score numeric, max_score numeric) LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $$
DECLARE ex public.exercises; correct_count int := 0; total int := 0; q jsonb; q_idx int := 0; sel jsonb; attempts int; norm_sel text[]; norm_ans text[]; mp int[]; mapped jsonb; nr int;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  SELECT * INTO ex FROM public.exercises WHERE id = _exercise_id;
  IF NOT FOUND OR NOT ex.published THEN RAISE EXCEPTION 'Exercise not available'; END IF;
  IF NOT public.can_student_access_exercise(_exercise_id, auth.uid()) THEN RAISE EXCEPTION 'Exercise not assigned to you'; END IF;
  SELECT COUNT(*) INTO attempts FROM public.exercise_submissions WHERE exercise_id = ex.id AND student_id = auth.uid();
  IF attempts >= ex.max_attempts THEN RAISE EXCEPTION 'No attempts left'; END IF;
  IF ex.type = 'mcq' THEN
    FOR q IN SELECT * FROM jsonb_array_elements(ex.content->'questions') LOOP
      sel := _answers -> q_idx::text;
      IF sel IS NOT NULL AND (q->'correct') = sel THEN correct_count := correct_count + 1; END IF;
      q_idx := q_idx + 1; total := total + 1;
    END LOOP;
  ELSIF ex.type = 'true_false' THEN
    FOR q IN SELECT * FROM jsonb_array_elements(ex.content->'questions') LOOP
      sel := _answers -> q_idx::text;
      IF sel IS NOT NULL AND (q->>'correct')::boolean = (sel#>>'{}')::boolean THEN correct_count := correct_count + 1; END IF;
      q_idx := q_idx + 1; total := total + 1;
    END LOOP;
  ELSIF ex.type = 'fill_blank' THEN
    FOR q IN SELECT * FROM jsonb_array_elements(ex.content->'questions') LOOP
      sel := _answers -> q_idx::text;
      IF sel IS NOT NULL THEN
        norm_sel := ARRAY(SELECT lower(trim(x)) FROM jsonb_array_elements_text(sel) x);
        norm_ans := ARRAY(SELECT lower(trim(x)) FROM jsonb_array_elements_text(q->'blanks') x);
        IF norm_sel = norm_ans THEN correct_count := correct_count + 1; END IF;
      END IF;
      q_idx := q_idx + 1; total := total + 1;
    END LOOP;
  ELSIF ex.type = 'matching' THEN
    FOR q IN SELECT * FROM jsonb_array_elements(ex.content->'questions') LOOP
      sel := _answers -> q_idx::text;
      IF sel IS NOT NULL AND jsonb_typeof(sel) = 'array' AND jsonb_typeof(q->'right') = 'array' THEN
        nr := jsonb_array_length(q->'right');
        mp := public.exercise_match_perm(ex.id, auth.uid(), q_idx, nr);
        SELECT COALESCE(jsonb_agg(CASE WHEN t.x ~ '^[0-9]+$' AND t.x::int < nr THEN to_jsonb(mp[t.x::int + 1]) ELSE to_jsonb(-1) END ORDER BY t.ord), '[]'::jsonb)
          INTO mapped FROM jsonb_array_elements_text(sel) WITH ORDINALITY AS t(x, ord);
        IF mapped = (q->'correct') THEN correct_count := correct_count + 1; END IF;
      END IF;
      q_idx := q_idx + 1; total := total + 1;
    END LOOP;
  ELSIF ex.type = 'ordering' THEN
    FOR q IN SELECT * FROM jsonb_array_elements(ex.content->'questions') LOOP
      sel := _answers -> q_idx::text;
      IF sel IS NOT NULL AND sel = (q->'correct') THEN correct_count := correct_count + 1; END IF;
      q_idx := q_idx + 1; total := total + 1;
    END LOOP;
  ELSIF ex.type = 'flashcards' THEN
    total := COALESCE(jsonb_array_length(ex.content->'cards'), 0); correct_count := total;
  ELSE
    total := COALESCE(jsonb_array_length(ex.content->'questions'), 0);
  END IF;
  INSERT INTO public.exercise_submissions(exercise_id, student_id, answers, score, max_score, attempt_number, time_taken_seconds)
  VALUES (_exercise_id, auth.uid(), _answers, correct_count, total, attempts + 1, _time_taken_seconds);
  IF correct_count > 0 THEN
    UPDATE public.profiles SET points = points + (correct_count * 10) WHERE id = auth.uid() AND track = 'kids';
  END IF;
  score := correct_count; max_score := total; RETURN NEXT;
END $$;

-- Students no longer read exercises directly (that is what exposed the answers).
DROP POLICY IF EXISTS "Students view accessible published exercises" ON public.exercises;

NOTIFY pgrst, 'reload schema';
COMMIT;
