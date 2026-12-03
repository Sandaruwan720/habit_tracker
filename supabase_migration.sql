-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Complete Idempotent Supabase SQL Migration
-- Run this entire script in: Supabase Dashboard → SQL Editor → New Query
-- Safe to re-run on existing projects (idempotent).
-- ─────────────────────────────────────────────────────────────────────────────

-- ── 1. Shared updated_at trigger function ─────────────────────────────────────

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ── 2. Core tables (habits, habit_logs, tasks, profiles) ──────────────────────

CREATE TABLE IF NOT EXISTS public.profiles (
  user_id      UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT,
  avatar_path  TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.habits (
  id            TEXT        PRIMARY KEY,
  user_id       UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name          TEXT        NOT NULL,
  description   TEXT,
  color         BIGINT      DEFAULT 4282532963,
  icon          TEXT        DEFAULT 'check_circle',
  frequency     TEXT        DEFAULT 'daily',
  target_count  INTEGER     DEFAULT 1,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_deleted    BOOLEAN     DEFAULT FALSE,
  version       BIGINT      NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.habit_logs (
  id            TEXT        PRIMARY KEY,
  habit_id      TEXT        NOT NULL REFERENCES public.habits(id) ON DELETE CASCADE,
  user_id       UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  completed_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  note          TEXT,
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_deleted    BOOLEAN     DEFAULT FALSE,
  version       BIGINT      NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS public.tasks (
  id           TEXT        PRIMARY KEY,
  user_id      UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title        TEXT        NOT NULL,
  description  TEXT,
  priority     SMALLINT    NOT NULL DEFAULT 2 CHECK (priority BETWEEN 1 AND 3),
  due_on       DATE,
  completed_at TIMESTAMPTZ,
  status       TEXT        NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed')),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  is_deleted   BOOLEAN     NOT NULL DEFAULT FALSE,
  version      BIGINT      NOT NULL DEFAULT 1
);

ALTER TABLE public.habits     ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE public.habit_logs ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;
ALTER TABLE public.tasks      ADD COLUMN IF NOT EXISTS version BIGINT NOT NULL DEFAULT 1;

-- ── 3. Indices ────────────────────────────────────────────────────────────────

CREATE INDEX IF NOT EXISTS idx_habits_user_updated
  ON public.habits(user_id, updated_at);

CREATE INDEX IF NOT EXISTS idx_logs_user_updated
  ON public.habit_logs(user_id, updated_at);

CREATE INDEX IF NOT EXISTS idx_tasks_user_status_due
  ON public.tasks(user_id, status, due_on);

CREATE INDEX IF NOT EXISTS idx_tasks_user_updated
  ON public.tasks(user_id, updated_at);

-- ── 4. updated_at triggers ────────────────────────────────────────────────────

DROP TRIGGER IF EXISTS profiles_set_updated_at ON public.profiles;
CREATE TRIGGER profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS habits_set_updated_at ON public.habits;
CREATE TRIGGER habits_set_updated_at
  BEFORE UPDATE ON public.habits
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS habit_logs_set_updated_at ON public.habit_logs;
CREATE TRIGGER habit_logs_set_updated_at
  BEFORE UPDATE ON public.habit_logs
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS tasks_set_updated_at ON public.tasks;
CREATE TRIGGER tasks_set_updated_at
  BEFORE UPDATE ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ── 5. Enable Row Level Security (RLS) & Owner Policies ───────────────────────

ALTER TABLE public.profiles   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habits     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks      ENABLE ROW LEVEL SECURITY;

-- Drop any pre-existing or restrictive policies before recreating owner policies
DO $$
DECLARE
  pol RECORD;
BEGIN
  FOR pol IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('profiles', 'habits', 'habit_logs', 'tasks')
  LOOP
    EXECUTE format(
      'DROP POLICY IF EXISTS %I ON %I.%I',
      pol.policyname, pol.schemaname, pol.tablename
    );
  END LOOP;
END $$;

-- profiles
CREATE POLICY profiles_owner_select ON public.profiles
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE POLICY profiles_owner_insert ON public.profiles
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

CREATE POLICY profiles_owner_update ON public.profiles
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- habits
CREATE POLICY habits_owner_select ON public.habits
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE POLICY habits_owner_insert ON public.habits
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

CREATE POLICY habits_owner_update ON public.habits
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY habits_owner_delete ON public.habits
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

-- habit_logs
CREATE POLICY habit_logs_owner_select ON public.habit_logs
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE POLICY habit_logs_owner_insert ON public.habit_logs
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

CREATE POLICY habit_logs_owner_update ON public.habit_logs
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY habit_logs_owner_delete ON public.habit_logs
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

-- tasks
CREATE POLICY tasks_owner_select ON public.tasks
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE POLICY tasks_owner_insert ON public.tasks
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

CREATE POLICY tasks_owner_update ON public.tasks
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY tasks_owner_delete ON public.tasks
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

-- Least-privilege table grants
REVOKE ALL ON public.profiles, public.habits, public.habit_logs, public.tasks FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles, public.habits, public.habit_logs, public.tasks TO authenticated;

-- ── 6. Optional auth.users profile trigger & backfill ─────────────────────────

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

-- ── 7. Composite ownership constraint on habit_logs → habits ──────────────────

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.habits'::regclass
      AND conname = 'habits_user_id_id_unique'
  ) THEN
    ALTER TABLE public.habits
      ADD CONSTRAINT habits_user_id_id_unique UNIQUE (user_id, id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.habit_logs'::regclass
      AND conname = 'habit_logs_owner_habit_fk'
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

NOTIFY pgrst, 'reload schema';

-- Verify active RLS policies after running:
SELECT tablename, policyname, permissive, roles, cmd
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('profiles', 'habits', 'habit_logs', 'tasks')
ORDER BY tablename, policyname;
