-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Migration 005: Sync Revisions, Soft-Delete Metadata, Realtime, & Wi-Fi Sync Pref
-- Run in: Supabase Dashboard -> SQL Editor (idempotent)
-- ─────────────────────────────────────────────────────────────────────────────

CREATE SEQUENCE IF NOT EXISTS public.sync_revision_seq START 1;
GRANT USAGE, SELECT ON SEQUENCE public.sync_revision_seq TO authenticated;

CREATE OR REPLACE FUNCTION public.assign_sync_metadata()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  NEW.updated_at = NOW();
  NEW.server_revision = nextval('public.sync_revision_seq');
  IF NEW.is_deleted IS TRUE THEN
    NEW.deleted_at = COALESCE(NEW.deleted_at, NOW());
  ELSE
    NEW.deleted_at = NULL;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

ALTER TABLE public.user_preferences
  ADD COLUMN IF NOT EXISTS reminders_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS celebrations BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS wifi_only_sync BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

ALTER TABLE public.habits
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS last_synced_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS server_revision BIGINT NOT NULL DEFAULT 0;

ALTER TABLE public.habit_logs
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS last_synced_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS server_revision BIGINT NOT NULL DEFAULT 0;

ALTER TABLE public.tasks
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS last_synced_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS server_revision BIGINT NOT NULL DEFAULT 0;

DROP TRIGGER IF EXISTS habits_assign_sync_metadata ON public.habits;
CREATE TRIGGER habits_assign_sync_metadata
  BEFORE INSERT OR UPDATE ON public.habits
  FOR EACH ROW EXECUTE FUNCTION public.assign_sync_metadata();

DROP TRIGGER IF EXISTS habit_logs_assign_sync_metadata ON public.habit_logs;
CREATE TRIGGER habit_logs_assign_sync_metadata
  BEFORE INSERT OR UPDATE ON public.habit_logs
  FOR EACH ROW EXECUTE FUNCTION public.assign_sync_metadata();

DROP TRIGGER IF EXISTS tasks_assign_sync_metadata ON public.tasks;
CREATE TRIGGER tasks_assign_sync_metadata
  BEFORE INSERT OR UPDATE ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.assign_sync_metadata();

CREATE UNIQUE INDEX IF NOT EXISTS idx_habit_logs_unique_occurrence
  ON public.habit_logs (user_id, habit_id, completed_at)
  WHERE is_deleted IS NOT TRUE;

CREATE INDEX IF NOT EXISTS idx_habits_user_revision
  ON public.habits (user_id, server_revision);

CREATE INDEX IF NOT EXISTS idx_logs_user_revision
  ON public.habit_logs (user_id, server_revision);

CREATE INDEX IF NOT EXISTS idx_tasks_user_revision
  ON public.tasks (user_id, server_revision);

DO $$
DECLARE
  t TEXT;
BEGIN
  FOREACH t IN ARRAY ARRAY['habits', 'habit_logs', 'tasks', 'user_preferences', 'profiles']
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = t
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
EXCEPTION WHEN undefined_object OR insufficient_privilege THEN
  RAISE NOTICE 'Skipped supabase_realtime publication update due to permissions.';
END $$;

NOTIFY pgrst, 'reload schema';
