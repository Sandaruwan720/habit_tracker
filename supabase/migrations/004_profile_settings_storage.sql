-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Migration 004: User Profile, Preferences, Storage & Security RLS
-- Safe to re-run (idempotent).
-- ─────────────────────────────────────────────────────────────────────────────

-- ── 1. Extend public.profiles with private profile metadata & versioning ──────

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS full_name            TEXT,
  ADD COLUMN IF NOT EXISTS username             TEXT,
  ADD COLUMN IF NOT EXISTS bio                  TEXT,
  ADD COLUMN IF NOT EXISTS date_of_birth        DATE,
  ADD COLUMN IF NOT EXISTS gender               TEXT,
  ADD COLUMN IF NOT EXISTS phone_number         TEXT,
  ADD COLUMN IF NOT EXISTS country              TEXT,
  ADD COLUMN IF NOT EXISTS motivation_statement TEXT,
  ADD COLUMN IF NOT EXISTS avatar_updated_at    TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS is_profile_private   BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS version              BIGINT      NOT NULL DEFAULT 1;

CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_username_unique
  ON public.profiles (LOWER(username))
  WHERE username IS NOT NULL AND LENGTH(TRIM(username)) > 0;

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS profiles_owner_delete ON public.profiles;
CREATE POLICY profiles_owner_delete ON public.profiles
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

REVOKE ALL ON public.profiles FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles TO authenticated;

-- ── 2. Extend public.user_preferences with full settings & notifications ──────

CREATE TABLE IF NOT EXISTS public.user_preferences (
  user_id                        UUID        PRIMARY KEY REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  theme_mode                     TEXT        NOT NULL DEFAULT 'dark' CHECK (theme_mode IN ('system', 'light', 'dark')),
  accent_color_key               TEXT        NOT NULL DEFAULT 'indigo',
  language_code                  TEXT        NOT NULL DEFAULT 'en',
  week_start                     SMALLINT    NOT NULL DEFAULT 1 CHECK (week_start BETWEEN 1 AND 7),
  use_24_hour_format             BOOLEAN     NOT NULL DEFAULT FALSE,
  date_format                    TEXT        NOT NULL DEFAULT 'MMM d, y',
  time_zone                      TEXT        NOT NULL DEFAULT 'UTC',
  default_reminder_time          TEXT        NOT NULL DEFAULT '09:00',
  daily_reset_hour               SMALLINT    NOT NULL DEFAULT 0 CHECK (daily_reset_hour BETWEEN 0 AND 23),
  weekly_target_mode             TEXT        NOT NULL DEFAULT 'calendar',
  monthly_target_mode            TEXT        NOT NULL DEFAULT 'calendar',
  default_dashboard_view         TEXT        NOT NULL DEFAULT 'today',
  habit_sort_order               TEXT        NOT NULL DEFAULT 'created_asc',
  show_streaks                   BOOLEAN     NOT NULL DEFAULT TRUE,
  show_progress_percent          BOOLEAN     NOT NULL DEFAULT TRUE,
  notifications_enabled          BOOLEAN     NOT NULL DEFAULT FALSE,
  daily_habit_reminders          BOOLEAN     NOT NULL DEFAULT TRUE,
  weekly_progress_reminders      BOOLEAN     NOT NULL DEFAULT TRUE,
  monthly_progress_summaries     BOOLEAN     NOT NULL DEFAULT FALSE,
  incomplete_habit_reminders     BOOLEAN     NOT NULL DEFAULT TRUE,
  streak_reminders               BOOLEAN     NOT NULL DEFAULT TRUE,
  goal_achievement_notifications BOOLEAN     NOT NULL DEFAULT TRUE,
  quiet_hours_enabled            BOOLEAN     NOT NULL DEFAULT FALSE,
  quiet_hours_start              TEXT        NOT NULL DEFAULT '22:00',
  quiet_hours_end                TEXT        NOT NULL DEFAULT '07:00',
  notification_sound             BOOLEAN     NOT NULL DEFAULT TRUE,
  notification_vibration         BOOLEAN     NOT NULL DEFAULT TRUE,
  auto_sync_enabled              BOOLEAN     NOT NULL DEFAULT TRUE,
  app_lock_enabled               BOOLEAN     NOT NULL DEFAULT FALSE,
  biometrics_enabled             BOOLEAN     NOT NULL DEFAULT FALSE,
  version                        BIGINT      NOT NULL DEFAULT 1,
  updated_at                     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.user_preferences
  ADD COLUMN IF NOT EXISTS accent_color_key               TEXT     NOT NULL DEFAULT 'indigo',
  ADD COLUMN IF NOT EXISTS language_code                  TEXT     NOT NULL DEFAULT 'en',
  ADD COLUMN IF NOT EXISTS use_24_hour_format             BOOLEAN  NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS date_format                    TEXT     NOT NULL DEFAULT 'MMM d, y',
  ADD COLUMN IF NOT EXISTS default_reminder_time          TEXT     NOT NULL DEFAULT '09:00',
  ADD COLUMN IF NOT EXISTS daily_reset_hour               SMALLINT NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS weekly_target_mode             TEXT     NOT NULL DEFAULT 'calendar',
  ADD COLUMN IF NOT EXISTS monthly_target_mode            TEXT     NOT NULL DEFAULT 'calendar',
  ADD COLUMN IF NOT EXISTS default_dashboard_view         TEXT     NOT NULL DEFAULT 'today',
  ADD COLUMN IF NOT EXISTS habit_sort_order               TEXT     NOT NULL DEFAULT 'created_asc',
  ADD COLUMN IF NOT EXISTS show_streaks                   BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS show_progress_percent          BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS daily_habit_reminders          BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS weekly_progress_reminders      BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS monthly_progress_summaries     BOOLEAN  NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS incomplete_habit_reminders     BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS streak_reminders               BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS goal_achievement_notifications BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS quiet_hours_enabled            BOOLEAN  NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS quiet_hours_start              TEXT     NOT NULL DEFAULT '22:00',
  ADD COLUMN IF NOT EXISTS quiet_hours_end                TEXT     NOT NULL DEFAULT '07:00',
  ADD COLUMN IF NOT EXISTS notification_sound             BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS notification_vibration         BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS auto_sync_enabled              BOOLEAN  NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS app_lock_enabled               BOOLEAN  NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS biometrics_enabled             BOOLEAN  NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS version                        BIGINT   NOT NULL DEFAULT 1;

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

DROP POLICY IF EXISTS user_preferences_owner_delete ON public.user_preferences;
CREATE POLICY user_preferences_owner_delete ON public.user_preferences
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

REVOKE ALL ON public.user_preferences FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.user_preferences TO authenticated;

-- ── 3. Supabase Storage bucket & owner-only RLS for avatars ───────────────────

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'avatars',
  'avatars',
  FALSE,
  5242880,
  ARRAY['image/png', 'image/jpeg', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DO $$
BEGIN
  DROP POLICY IF EXISTS avatars_owner_select ON storage.objects;
  CREATE POLICY avatars_owner_select ON storage.objects
    FOR SELECT TO authenticated
    USING (
      bucket_id = 'avatars'
      AND (storage.foldername(name))[1] = auth.uid()::text
    );

  DROP POLICY IF EXISTS avatars_owner_insert ON storage.objects;
  CREATE POLICY avatars_owner_insert ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (
      bucket_id = 'avatars'
      AND (storage.foldername(name))[1] = auth.uid()::text
    );

  DROP POLICY IF EXISTS avatars_owner_update ON storage.objects;
  CREATE POLICY avatars_owner_update ON storage.objects
    FOR UPDATE TO authenticated
    USING (
      bucket_id = 'avatars'
      AND (storage.foldername(name))[1] = auth.uid()::text
    )
    WITH CHECK (
      bucket_id = 'avatars'
      AND (storage.foldername(name))[1] = auth.uid()::text
    );

  DROP POLICY IF EXISTS avatars_owner_delete ON storage.objects;
  CREATE POLICY avatars_owner_delete ON storage.objects
    FOR DELETE TO authenticated
    USING (
      bucket_id = 'avatars'
      AND (storage.foldername(name))[1] = auth.uid()::text
    );
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'Run storage.objects policy creation as project owner / Dashboard SQL Editor.';
END $$;

NOTIFY pgrst, 'reload schema';
