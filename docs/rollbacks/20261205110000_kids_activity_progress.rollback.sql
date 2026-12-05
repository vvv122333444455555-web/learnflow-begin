-- ROLLBACK for 20261205110000_kids_activity_progress.sql (manual only; not a migration).
-- DESTROYS all recorded Kids activity progress. Export it first if you need it.
BEGIN;
DROP FUNCTION IF EXISTS public.record_kids_activity(text, integer, text, integer, integer);
DROP TABLE IF EXISTS public.kids_activity_progress;
NOTIFY pgrst, 'reload schema';
COMMIT;
