-- Repair owner-scoped habit sync on an existing HabitFlow database.
-- Keep other policies in place for review and preserve existing rows.

BEGIN;

ALTER TABLE public.habits ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS habits_owner_select ON public.habits;
CREATE POLICY habits_owner_select ON public.habits
  FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS habits_owner_insert ON public.habits;
CREATE POLICY habits_owner_insert ON public.habits
  FOR INSERT TO authenticated
  WITH CHECK (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS habits_owner_update ON public.habits;
CREATE POLICY habits_owner_update ON public.habits
  FOR UPDATE TO authenticated
  USING (user_id = (SELECT auth.uid()))
  WITH CHECK (user_id = (SELECT auth.uid()));

-- PostgreSQL combines permissive policies with OR. Keep owner checks in
-- effect even when an older permissive policy is still present.
DROP POLICY IF EXISTS habits_sync_owner_guard ON public.habits;
CREATE POLICY habits_sync_owner_guard ON public.habits
  AS RESTRICTIVE FOR ALL TO authenticated
  USING (user_id = (SELECT auth.uid()))
  WITH CHECK (user_id = (SELECT auth.uid()));

REVOKE ALL ON public.habits FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.habits TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
