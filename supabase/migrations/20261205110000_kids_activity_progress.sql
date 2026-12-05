-- =============================================================================
-- LearnFlow Kids: per-account activity progress (Unit 1 and later units).
-- NOT applied to any database by this change. Purely additive: one new table and
-- one new function; nothing existing is altered.
--
-- Design
--  * Progress belongs to the signed-in ACCOUNT today (account_id). learner_id is the
--    person who actually learns; it equals account_id now (CHECK below) and is the
--    column that will point at a managed child profile later. At that point drop the
--    constraint kids_progress_learner_is_account and add a foreign key; rows already
--    written stay valid (learner_id = the parent's id until migrated).
--  * Clients can only READ their own rows. Writes go through record_kids_activity(),
--    which checks the account type and the score bounds. Scores are reported by the
--    app (activities run in the browser), so progress is for motivation only: it never
--    awards points, badges or anything with value.
--  * No microphone data, audio, free text or personal data is stored: only a key,
--    a score and counters.
-- Rollback: docs/rollbacks/20261205110000_kids_activity_progress.rollback.sql
-- =============================================================================
BEGIN;

DO $$
BEGIN
  IF to_regclass('public.profiles') IS NULL OR to_regprocedure('public.has_role(uuid, public.app_role)') IS NULL THEN
    RAISE EXCEPTION 'Refusing to apply: profiles / has_role missing';
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.kids_activity_progress (
  account_id        uuid        NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  learner_id        uuid        NOT NULL,
  unit              text        NOT NULL CHECK (unit ~ '^[a-z0-9-]{1,32}$'),
  lesson            integer     NOT NULL CHECK (lesson BETWEEN 1 AND 100),
  activity_key      text        NOT NULL CHECK (activity_key ~ '^[a-z0-9._-]{1,64}$'),
  best_score        integer     NOT NULL CHECK (best_score >= 0),
  max_score         integer     NOT NULL CHECK (max_score BETWEEN 1 AND 100),
  attempts          integer     NOT NULL DEFAULT 1 CHECK (attempts >= 1),
  first_attempt_at  timestamptz NOT NULL DEFAULT now(),
  last_attempt_at   timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (account_id, learner_id, unit, lesson, activity_key),
  CONSTRAINT kids_progress_score_bounds CHECK (best_score <= max_score),
  CONSTRAINT kids_progress_learner_is_account CHECK (learner_id = account_id)
);

ALTER TABLE public.kids_activity_progress ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.kids_activity_progress FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.kids_activity_progress TO authenticated;
GRANT ALL ON TABLE public.kids_activity_progress TO service_role;

DROP POLICY IF EXISTS "Read own kids progress" ON public.kids_activity_progress;
CREATE POLICY "Read own kids progress" ON public.kids_activity_progress FOR SELECT TO authenticated
  USING (account_id = auth.uid());
DROP POLICY IF EXISTS "Admins read kids progress" ON public.kids_activity_progress;
CREATE POLICY "Admins read kids progress" ON public.kids_activity_progress FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

CREATE OR REPLACE FUNCTION public.record_kids_activity(_unit text, _lesson integer, _activity_key text, _score integer, _max integer)
RETURNS public.kids_activity_progress
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE p public.profiles; r public.kids_activity_progress;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Not authenticated'; END IF;
  IF public.has_role(auth.uid(), 'teacher') OR public.has_role(auth.uid(), 'admin') THEN RAISE EXCEPTION 'Student accounts only'; END IF;
  SELECT * INTO p FROM public.profiles WHERE id = auth.uid();
  IF NOT FOUND OR p.track IS DISTINCT FROM 'kids' OR p.account_type NOT IN ('parent', 'child') THEN
    RAISE EXCEPTION 'Kids accounts only';
  END IF;
  IF _score IS NULL OR _max IS NULL OR _max < 1 OR _max > 100 OR _score < 0 OR _score > _max THEN RAISE EXCEPTION 'Invalid score'; END IF;

  INSERT INTO public.kids_activity_progress AS k (account_id, learner_id, unit, lesson, activity_key, best_score, max_score)
  VALUES (auth.uid(), auth.uid(), _unit, _lesson, _activity_key, _score, _max)
  ON CONFLICT (account_id, learner_id, unit, lesson, activity_key) DO UPDATE SET
    attempts        = k.attempts + 1,
    last_attempt_at = now(),
    -- keep the better RESULT by ratio, so a changed max_score cannot lower the record
    best_score      = CASE WHEN EXCLUDED.best_score::numeric / EXCLUDED.max_score > k.best_score::numeric / k.max_score THEN EXCLUDED.best_score ELSE k.best_score END,
    max_score       = CASE WHEN EXCLUDED.best_score::numeric / EXCLUDED.max_score > k.best_score::numeric / k.max_score THEN EXCLUDED.max_score ELSE k.max_score END
  RETURNING k.* INTO r;
  RETURN r;
END $$;
REVOKE ALL ON FUNCTION public.record_kids_activity(text, integer, text, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_kids_activity(text, integer, text, integer, integer) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
