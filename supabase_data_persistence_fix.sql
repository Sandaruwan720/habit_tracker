-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Consolidated Data Persistence & Sync Fix (`supabase_data_persistence_fix.sql`)
-- Target Project: https://omhxptrgxkfrqpmbharb.supabase.co
-- Run in: Supabase Dashboard -> SQL Editor -> New Query
-- Safe, non-destructive & idempotent:
--   - Preserves all existing tables and user rows
--   - Fixes missing_table_PGRST205 (creates `public.user_preferences` + missing columns)
--   - Fixes pg_42501_habits (repairs schema/table/sequence grants & owner RLS policies)
--   - Adds sync metadata, partial unique constraints, indexes, storage policies,
--     and reloads PostgREST schema cache (`NOTIFY pgrst, 'reload schema'`)
-- ─────────────────────────────────────────────────────────────────────────────

BEGIN;

-- ── 1. Schema, Sequence & Trigger Functions ───────────────────────────────────

GRANT USAGE ON SCHEMA public TO authenticated;

CREATE SEQUENCE IF NOT EXISTS public.sync_revision_seq START 1;
GRANT USAGE, SELECT ON SEQUENCE public.sync_revision_seq TO authenticated;

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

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

-- ── 2. `public.profiles` + Auth Backfill ──────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.profiles (
  user_id              UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name            TEXT,
  display_name         TEXT,
  username             TEXT,
  bio                  TEXT,
  date_of_birth        DATE,
  gender               TEXT,
  phone_number         TEXT,
  country              TEXT,
  motivation_statement TEXT,
  avatar_path          TEXT,
  avatar_updated_at    TIMESTAMPTZ,
  is_profile_private   BOOLEAN     NOT NULL DEFAULT TRUE,
  version              BIGINT      NOT NULL DEFAULT 1,
  created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS full_name            TEXT,
  ADD COLUMN IF NOT EXISTS display_name         TEXT,
  ADD COLUMN IF NOT EXISTS username             TEXT,
  ADD COLUMN IF NOT EXISTS bio                  TEXT,
  ADD COLUMN IF NOT EXISTS date_of_birth        DATE,
  ADD COLUMN IF NOT EXISTS gender               TEXT,
  ADD COLUMN IF NOT EXISTS phone_number         TEXT,
  ADD COLUMN IF NOT EXISTS country              TEXT,
  ADD COLUMN IF NOT EXISTS motivation_statement TEXT,
  ADD COLUMN IF NOT EXISTS avatar_path          TEXT,
  ADD COLUMN IF NOT EXISTS avatar_updated_at    TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS is_profile_private   BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS version              BIGINT      NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS idx_profiles_username_unique
  ON public.profiles (LOWER(username))
  WHERE username IS NOT NULL AND LENGTH(TRIM(username)) > 0;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.profiles (user_id, display_name)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(NEW.email, '@', 1))
  )
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

DO $$
BEGIN
  DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
  CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

  INSERT INTO public.profiles (user_id, display_name)
  SELECT id, COALESCE(raw_user_meta_data->>'full_name', split_part(email, '@', 1))
  FROM auth.users
  ON CONFLICT (user_id) DO NOTHING;
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'Skipped auth.users trigger/backfill due to role permissions.';
END $$;

-- ── 3. `public.user_preferences` (Resolves missing_table_PGRST205) ────────────

CREATE TABLE IF NOT EXISTS public.user_preferences (
  user_id                        UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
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
  reminders_enabled              BOOLEAN     NOT NULL DEFAULT FALSE,
  daily_habit_reminders          BOOLEAN     NOT NULL DEFAULT TRUE,
  weekly_progress_reminders      BOOLEAN     NOT NULL DEFAULT TRUE,
  monthly_progress_summaries     BOOLEAN     NOT NULL DEFAULT FALSE,
  incomplete_habit_reminders     BOOLEAN     NOT NULL DEFAULT TRUE,
  streak_reminders               BOOLEAN     NOT NULL DEFAULT TRUE,
  goal_achievement_notifications BOOLEAN     NOT NULL DEFAULT TRUE,
  celebrations                   BOOLEAN     NOT NULL DEFAULT TRUE,
  quiet_hours_enabled            BOOLEAN     NOT NULL DEFAULT FALSE,
  quiet_hours_start              TEXT        NOT NULL DEFAULT '22:00',
  quiet_hours_end                TEXT        NOT NULL DEFAULT '07:00',
  notification_sound             BOOLEAN     NOT NULL DEFAULT TRUE,
  notification_vibration         BOOLEAN     NOT NULL DEFAULT TRUE,
  auto_sync_enabled              BOOLEAN     NOT NULL DEFAULT TRUE,
  wifi_only_sync                 BOOLEAN     NOT NULL DEFAULT FALSE,
  app_lock_enabled               BOOLEAN     NOT NULL DEFAULT FALSE,
  biometrics_enabled             BOOLEAN     NOT NULL DEFAULT FALSE,
  version                        BIGINT      NOT NULL DEFAULT 1,
  created_at                     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at                     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.user_preferences
  ADD COLUMN IF NOT EXISTS accent_color_key               TEXT        NOT NULL DEFAULT 'indigo',
  ADD COLUMN IF NOT EXISTS language_code                  TEXT        NOT NULL DEFAULT 'en',
  ADD COLUMN IF NOT EXISTS use_24_hour_format             BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS date_format                    TEXT        NOT NULL DEFAULT 'MMM d, y',
  ADD COLUMN IF NOT EXISTS time_zone                      TEXT        NOT NULL DEFAULT 'UTC',
  ADD COLUMN IF NOT EXISTS default_reminder_time          TEXT        NOT NULL DEFAULT '09:00',
  ADD COLUMN IF NOT EXISTS daily_reset_hour               SMALLINT    NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS weekly_target_mode             TEXT        NOT NULL DEFAULT 'calendar',
  ADD COLUMN IF NOT EXISTS monthly_target_mode            TEXT        NOT NULL DEFAULT 'calendar',
  ADD COLUMN IF NOT EXISTS default_dashboard_view         TEXT        NOT NULL DEFAULT 'today',
  ADD COLUMN IF NOT EXISTS habit_sort_order               TEXT        NOT NULL DEFAULT 'created_asc',
  ADD COLUMN IF NOT EXISTS show_streaks                   BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS show_progress_percent          BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS notifications_enabled          BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS reminders_enabled              BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS daily_habit_reminders          BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS weekly_progress_reminders      BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS monthly_progress_summaries     BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS incomplete_habit_reminders     BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS streak_reminders               BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS goal_achievement_notifications BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS celebrations                   BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS quiet_hours_enabled            BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS quiet_hours_start              TEXT        NOT NULL DEFAULT '22:00',
  ADD COLUMN IF NOT EXISTS quiet_hours_end                TEXT        NOT NULL DEFAULT '07:00',
  ADD COLUMN IF NOT EXISTS notification_sound             BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS notification_vibration         BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS auto_sync_enabled              BOOLEAN     NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS wifi_only_sync                 BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS app_lock_enabled               BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS biometrics_enabled             BOOLEAN     NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS version                        BIGINT      NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS created_at                     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS updated_at                     TIMESTAMPTZ NOT NULL DEFAULT NOW();

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.user_preferences'::regclass
      AND conname = 'user_preferences_user_id_fkey'
  ) THEN
    ALTER TABLE public.user_preferences DROP CONSTRAINT user_preferences_user_id_fkey;
    ALTER TABLE public.user_preferences
      ADD CONSTRAINT user_preferences_user_id_fkey
      FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
  END IF;
EXCEPTION WHEN others THEN
  RAISE NOTICE 'Skipped user_preferences FK adjustment: %', SQLERRM;
END $$;

-- ── 4. `habits`, `habit_logs`, and `tasks` Schema & Constraints ───────────────

CREATE TABLE IF NOT EXISTS public.habits (
  id              TEXT        PRIMARY KEY,
  user_id         UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name            TEXT        NOT NULL,
  description     TEXT,
  color           BIGINT      DEFAULT 4282532963,
  icon            TEXT        DEFAULT 'check_circle',
  frequency       TEXT        DEFAULT 'daily',
  target_count    INTEGER     DEFAULT 1,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ,
  last_synced_at  TIMESTAMPTZ,
  server_revision BIGINT      NOT NULL DEFAULT 0,
  is_deleted      BOOLEAN     NOT NULL DEFAULT FALSE,
  version         BIGINT      NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.habit_logs (
  id              TEXT        PRIMARY KEY,
  habit_id        TEXT        NOT NULL REFERENCES public.habits(id) ON DELETE CASCADE,
  user_id         UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  completed_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  note            TEXT,
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ,
  last_synced_at  TIMESTAMPTZ,
  server_revision BIGINT      NOT NULL DEFAULT 0,
  is_deleted      BOOLEAN     NOT NULL DEFAULT FALSE,
  version         BIGINT      NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.tasks (
  id              TEXT        PRIMARY KEY,
  user_id         UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title           TEXT        NOT NULL,
  description     TEXT,
  priority        SMALLINT    NOT NULL DEFAULT 2 CHECK (priority BETWEEN 1 AND 3),
  due_on          DATE,
  completed_at    TIMESTAMPTZ,
  status          TEXT        NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed')),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ,
  last_synced_at  TIMESTAMPTZ,
  server_revision BIGINT      NOT NULL DEFAULT 0,
  is_deleted      BOOLEAN     NOT NULL DEFAULT FALSE,
  version         BIGINT      NOT NULL DEFAULT 1
);

ALTER TABLE public.habits
  ADD COLUMN IF NOT EXISTS version         BIGINT      NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS deleted_at      TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS last_synced_at  TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS server_revision BIGINT      NOT NULL DEFAULT 0;

ALTER TABLE public.habit_logs
  ADD COLUMN IF NOT EXISTS version         BIGINT      NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS deleted_at      TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS last_synced_at  TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS server_revision BIGINT      NOT NULL DEFAULT 0;

ALTER TABLE public.tasks
  ADD COLUMN IF NOT EXISTS version         BIGINT      NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS deleted_at      TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS last_synced_at  TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS server_revision BIGINT      NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_habits_user_updated ON public.habits (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_habits_user_revision ON public.habits (user_id, server_revision);

CREATE INDEX IF NOT EXISTS idx_logs_user_updated ON public.habit_logs (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_logs_user_revision ON public.habit_logs (user_id, server_revision);
CREATE UNIQUE INDEX IF NOT EXISTS idx_habit_logs_unique_occurrence
  ON public.habit_logs (user_id, habit_id, completed_at)
  WHERE is_deleted IS NOT TRUE;

CREATE INDEX IF NOT EXISTS idx_tasks_user_status_due ON public.tasks (user_id, status, due_on);
CREATE INDEX IF NOT EXISTS idx_tasks_user_updated ON public.tasks (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_tasks_user_revision ON public.tasks (user_id, server_revision);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.habits'::regclass AND conname = 'habits_user_id_id_unique'
  ) THEN
    ALTER TABLE public.habits ADD CONSTRAINT habits_user_id_id_unique UNIQUE (user_id, id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.habit_logs'::regclass AND conname = 'habit_logs_owner_habit_fk'
  ) THEN
    ALTER TABLE public.habit_logs
      ADD CONSTRAINT habit_logs_owner_habit_fk
      FOREIGN KEY (user_id, habit_id)
      REFERENCES public.habits(user_id, id)
      ON DELETE CASCADE NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.habit_logs AS log
    WHERE NOT EXISTS (
      SELECT 1 FROM public.habits AS habit
      WHERE habit.id = log.habit_id AND habit.user_id = log.user_id
    )
  ) THEN
    ALTER TABLE public.habit_logs VALIDATE CONSTRAINT habit_logs_owner_habit_fk;
  END IF;
EXCEPTION WHEN others THEN
  RAISE NOTICE 'Skipped composite FK step: %', SQLERRM;
END $$;

-- ── 5. Triggers ───────────────────────────────────────────────────────────────

DROP TRIGGER IF EXISTS profiles_set_updated_at ON public.profiles;
CREATE TRIGGER profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS user_preferences_set_updated_at ON public.user_preferences;
CREATE TRIGGER user_preferences_set_updated_at
  BEFORE UPDATE ON public.user_preferences
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS habits_set_updated_at ON public.habits;
CREATE TRIGGER habits_set_updated_at
  BEFORE UPDATE ON public.habits
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS habits_assign_sync_metadata ON public.habits;
CREATE TRIGGER habits_assign_sync_metadata
  BEFORE INSERT OR UPDATE ON public.habits
  FOR EACH ROW EXECUTE FUNCTION public.assign_sync_metadata();

DROP TRIGGER IF EXISTS habit_logs_set_updated_at ON public.habit_logs;
CREATE TRIGGER habit_logs_set_updated_at
  BEFORE UPDATE ON public.habit_logs
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS habit_logs_assign_sync_metadata ON public.habit_logs;
CREATE TRIGGER habit_logs_assign_sync_metadata
  BEFORE INSERT OR UPDATE ON public.habit_logs
  FOR EACH ROW EXECUTE FUNCTION public.assign_sync_metadata();

DROP TRIGGER IF EXISTS tasks_set_updated_at ON public.tasks;
CREATE TRIGGER tasks_set_updated_at
  BEFORE UPDATE ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS tasks_assign_sync_metadata ON public.tasks;
CREATE TRIGGER tasks_assign_sync_metadata
  BEFORE INSERT OR UPDATE ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.assign_sync_metadata();

-- ── 6. Ownership RLS Policies & Authenticated Grants (Resolves pg_42501_habits)

ALTER TABLE public.profiles         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_preferences ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habits           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_logs       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks            ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  pol RECORD;
BEGIN
  FOR pol IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('profiles', 'user_preferences', 'habits', 'habit_logs', 'tasks')
  LOOP
    EXECUTE format(
      'DROP POLICY IF EXISTS %I ON %I.%I',
      pol.policyname, pol.schemaname, pol.tablename
    );
  END LOOP;
END $$;

CREATE POLICY profiles_owner_select ON public.profiles
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY profiles_owner_insert ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY profiles_owner_update ON public.profiles
  FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY profiles_owner_delete ON public.profiles
  FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

CREATE POLICY user_preferences_owner_select ON public.user_preferences
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY user_preferences_owner_insert ON public.user_preferences
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY user_preferences_owner_update ON public.user_preferences
  FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY user_preferences_owner_delete ON public.user_preferences
  FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

CREATE POLICY habits_owner_select ON public.habits
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY habits_owner_insert ON public.habits
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY habits_owner_update ON public.habits
  FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY habits_owner_delete ON public.habits
  FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

CREATE POLICY habit_logs_owner_select ON public.habit_logs
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY habit_logs_owner_insert ON public.habit_logs
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY habit_logs_owner_update ON public.habit_logs
  FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY habit_logs_owner_delete ON public.habit_logs
  FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

CREATE POLICY tasks_owner_select ON public.tasks
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));
CREATE POLICY tasks_owner_insert ON public.tasks
  FOR INSERT TO authenticated WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY tasks_owner_update ON public.tasks
  FOR UPDATE TO authenticated USING (user_id = (SELECT auth.uid())) WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY tasks_owner_delete ON public.tasks
  FOR DELETE TO authenticated USING (user_id = (SELECT auth.uid()));

REVOKE ALL ON public.profiles, public.user_preferences, public.habits, public.habit_logs, public.tasks FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles, public.user_preferences, public.habits, public.habit_logs, public.tasks TO authenticated;

-- ── 7. Private `avatars` Storage Bucket & Policies ────────────────────────────

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('avatars', 'avatars', FALSE, 5242880, ARRAY['image/png', 'image/jpeg', 'image/webp'])
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DO $$
BEGIN
  DROP POLICY IF EXISTS avatars_owner_select ON storage.objects;
  CREATE POLICY avatars_owner_select ON storage.objects
    FOR SELECT TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

  DROP POLICY IF EXISTS avatars_owner_insert ON storage.objects;
  CREATE POLICY avatars_owner_insert ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

  DROP POLICY IF EXISTS avatars_owner_update ON storage.objects;
  CREATE POLICY avatars_owner_update ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text)
    WITH CHECK (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);

  DROP POLICY IF EXISTS avatars_owner_delete ON storage.objects;
  CREATE POLICY avatars_owner_delete ON storage.objects
    FOR DELETE TO authenticated
    USING (bucket_id = 'avatars' AND (storage.foldername(name))[1] = auth.uid()::text);
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'Skipped storage.objects policy step due to role permissions.';
END $$;

-- ── 8. Realtime Publication ───────────────────────────────────────────────────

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
  RAISE NOTICE 'Skipped supabase_realtime publication update due to role permissions.';
END $$;

COMMIT;

-- Force PostgREST schema cache reload (resolves PGRST205 / PGRST204 immediately)
NOTIFY pgrst, 'reload schema';

-- ── 9. Post-Migration Verification Queries ────────────────────────────────────

SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public'
  AND table_name IN ('profiles', 'user_preferences', 'habits', 'habit_logs', 'tasks')
ORDER BY table_name;

SELECT tablename, policyname, permissive, roles, cmd
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('profiles', 'user_preferences', 'habits', 'habit_logs', 'tasks')
ORDER BY tablename, policyname;

SELECT grantee, table_name, privilege_type
FROM information_schema.role_table_grants
WHERE table_schema = 'public'
  AND grantee = 'authenticated'
  AND table_name IN ('profiles', 'user_preferences', 'habits', 'habit_logs', 'tasks')
ORDER BY table_name, privilege_type;
