-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Migration 001: Profiles, Ownership Constraints & RLS Policies
-- Run in: Supabase Dashboard → SQL Editor → New Query
-- Safe to re-run (idempotent).
-- ─────────────────────────────────────────────────────────────────────────────

-- ── 0. Ensure updated_at trigger function exists ─────────────────────────────

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ── 1. Profiles table ────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS public.profiles (
  user_id      UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name TEXT,
  avatar_path  TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

DROP TRIGGER IF EXISTS profiles_set_updated_at ON public.profiles;
CREATE TRIGGER profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- Auto-create profile row when a new auth user signs up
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

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Backfill profiles for existing auth users
INSERT INTO public.profiles (user_id, display_name)
SELECT id, COALESCE(raw_user_meta_data->>'full_name', split_part(email, '@', 1))
FROM auth.users
ON CONFLICT (user_id) DO NOTHING;

-- ── 2. Composite ownership constraint on habit_logs → habits ─────────────────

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

  -- Preserve historical rows while enforcing ownership on new changes.
  IF NOT EXISTS (
    SELECT 1 FROM public.habit_logs AS log
    WHERE NOT EXISTS (
      SELECT 1 FROM public.habits AS habit
      WHERE habit.id = log.habit_id AND habit.user_id = log.user_id
    )
  ) THEN
    ALTER TABLE public.habit_logs VALIDATE CONSTRAINT habit_logs_owner_habit_fk;
  END IF;
END $$;

-- ── 3. Enable Row Level Security (RLS) ───────────────────────────────────────

ALTER TABLE public.profiles   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habits     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_logs ENABLE ROW LEVEL SECURITY;

-- ── 4. Owner-only policies for authenticated users ───────────────────────────

-- profiles
DROP POLICY IF EXISTS profiles_owner_select ON public.profiles;
CREATE POLICY profiles_owner_select ON public.profiles
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS profiles_owner_insert ON public.profiles;
CREATE POLICY profiles_owner_insert ON public.profiles
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS profiles_owner_update ON public.profiles;
CREATE POLICY profiles_owner_update ON public.profiles
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- habits
DROP POLICY IF EXISTS habits_owner_select ON public.habits;
CREATE POLICY habits_owner_select ON public.habits
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS habits_owner_insert ON public.habits;
CREATE POLICY habits_owner_insert ON public.habits
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS habits_owner_update ON public.habits;
CREATE POLICY habits_owner_update ON public.habits
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS habits_owner_delete ON public.habits;
CREATE POLICY habits_owner_delete ON public.habits
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

-- habit_logs
DROP POLICY IF EXISTS habit_logs_owner_select ON public.habit_logs;
CREATE POLICY habit_logs_owner_select ON public.habit_logs
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS habit_logs_owner_insert ON public.habit_logs;
CREATE POLICY habit_logs_owner_insert ON public.habit_logs
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS habit_logs_owner_update ON public.habit_logs;
CREATE POLICY habit_logs_owner_update ON public.habit_logs
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS habit_logs_owner_delete ON public.habit_logs;
CREATE POLICY habit_logs_owner_delete ON public.habit_logs
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

-- Revoke anonymous access to user-owned tables
REVOKE ALL ON public.profiles, public.habits, public.habit_logs FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles, public.habits, public.habit_logs TO authenticated;
