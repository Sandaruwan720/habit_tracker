-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Migration 003: Record Versioning & Offline Conflict Support
-- Safe to re-run (idempotent).
-- ─────────────────────────────────────────────────────────────────────────────

ALTER TABLE public.habits
  ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;

ALTER TABLE public.habit_logs
  ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;

ALTER TABLE public.tasks
  ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;

CREATE TABLE IF NOT EXISTS public.user_preferences (
  user_id           UUID        PRIMARY KEY REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  theme_mode        TEXT        NOT NULL DEFAULT 'dark' CHECK (theme_mode IN ('system', 'light', 'dark')),
  week_start        SMALLINT    NOT NULL DEFAULT 1 CHECK (week_start BETWEEN 1 AND 7),
  time_zone         TEXT        NOT NULL DEFAULT 'UTC',
  reminders_enabled BOOLEAN     NOT NULL DEFAULT FALSE,
  celebrations      BOOLEAN     NOT NULL DEFAULT TRUE,
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DROP TRIGGER IF EXISTS user_preferences_set_updated_at ON public.user_preferences;
CREATE TRIGGER user_preferences_set_updated_at
  BEFORE UPDATE ON public.user_preferences
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.user_preferences ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS user_preferences_owner_select ON public.user_preferences;
CREATE POLICY user_preferences_owner_select ON public.user_preferences
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS user_preferences_owner_insert ON public.user_preferences;
CREATE POLICY user_preferences_owner_insert ON public.user_preferences
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS user_preferences_owner_update ON public.user_preferences;
CREATE POLICY user_preferences_owner_update ON public.user_preferences
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

REVOKE ALL ON public.user_preferences FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.user_preferences TO authenticated;

NOTIFY pgrst, 'reload schema';
