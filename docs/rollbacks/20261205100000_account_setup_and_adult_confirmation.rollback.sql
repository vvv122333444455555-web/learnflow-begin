-- ROLLBACK for 20261205100000_account_setup_and_adult_confirmation.sql (manual only; not a migration).
-- Restores the previous handle_new_user (drizzle 0001 original) and the single FOR ALL adult
-- policy on ai_chat_messages, and removes the two RPCs. The three new profiles columns are
-- KEPT (they hold data and are harmless; dropping them would lose the confirmations).
-- Effect: new Google sign-ups go back to being silent adult accounts with AI chat.
BEGIN;
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE meta jsonb := COALESCE(NEW.raw_user_meta_data,'{}'::jsonb); next_type text; next_track text;
BEGIN
 IF meta->>'account_type'='child' THEN RAISE EXCEPTION 'Please register a parent account for the kids product'; END IF;
 next_type := CASE WHEN meta->>'track'='kids' OR meta->>'account_type'='parent' THEN 'parent' ELSE 'adult' END;
 next_track := CASE WHEN next_type='parent' THEN 'kids' ELSE 'adults' END;
 INSERT INTO public.profiles(id,full_name,email,track,account_type)
 VALUES(NEW.id,COALESCE(meta->>'full_name',meta->>'name'),NEW.email,next_track,next_type)
 ON CONFLICT(id) DO NOTHING;
 RETURN NEW;
END $$;

DROP POLICY IF EXISTS "Adults read own chat messages" ON public.ai_chat_messages;
DROP POLICY IF EXISTS "Confirmed adults add own chat messages" ON public.ai_chat_messages;
DROP POLICY IF EXISTS "Adults manage own chat messages" ON public.ai_chat_messages;
CREATE POLICY "Adults manage own chat messages" ON public.ai_chat_messages FOR ALL TO authenticated
 USING(user_id=auth.uid() AND EXISTS(SELECT 1 FROM profiles p WHERE p.id=auth.uid() AND p.account_type='adult' AND p.track='adults'))
 WITH CHECK(user_id=auth.uid() AND EXISTS(SELECT 1 FROM profiles p WHERE p.id=auth.uid() AND p.account_type='adult' AND p.track='adults'));
DROP FUNCTION IF EXISTS public.complete_account_setup(text, boolean);
DROP FUNCTION IF EXISTS public.confirm_adult_account();
NOTIFY pgrst, 'reload schema';
COMMIT;
