-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Phase 1 Migration: Profiles, RLS & Private Avatar Storage
-- Aligns with HabitFlow_Flutter_Full_Project_Specification_v2.md (§11.2, §11.3)
-- Safe to re-run (idempotent). Run via `supabase db push` or Dashboard SQL Editor.
-- ─────────────────────────────────────────────────────────────────────────────

-- 0. Shared updated_at trigger helper
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

-- 1. If an earlier prototype created public.profiles with `user_id` instead of `id`,
-- normalize safely; otherwise create the v2 profiles table directly.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'profiles'
      AND column_name = 'user_id'
  ) AND NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'profiles'
      AND column_name = 'id'
  ) THEN
    ALTER TABLE public.profiles RENAME COLUMN user_id TO id;
  END IF;
END $$;

CREATE TABLE IF NOT EXISTS public.profiles (
  id             UUID        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name   TEXT,
  avatar_path    TEXT,
  timezone       TEXT        NOT NULL DEFAULT 'UTC',
  locale         TEXT        NOT NULL DEFAULT 'en',
  week_starts_on SMALLINT    NOT NULL DEFAULT 1 CHECK (week_starts_on BETWEEN 1 AND 7),
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS display_name   TEXT,
  ADD COLUMN IF NOT EXISTS avatar_path    TEXT,
  ADD COLUMN IF NOT EXISTS timezone       TEXT        NOT NULL DEFAULT 'UTC',
  ADD COLUMN IF NOT EXISTS locale         TEXT        NOT NULL DEFAULT 'en',
  ADD COLUMN IF NOT EXISTS week_starts_on SMALLINT    NOT NULL DEFAULT 1,
  ADD COLUMN IF NOT EXISTS created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ADD COLUMN IF NOT EXISTS updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW();

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.profiles'::regclass
      AND conname = 'profiles_week_starts_on_check'
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_week_starts_on_check
      CHECK (week_starts_on BETWEEN 1 AND 7);
  END IF;
END $$;

DROP TRIGGER IF EXISTS profiles_set_updated_at ON public.profiles;
CREATE TRIGGER profiles_set_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 2. Automatically provision a profile row whenever an auth.users record is created
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, display_name)
  VALUES (
    NEW.id,
    NULLIF(
      TRIM(
        COALESCE(
          NEW.raw_user_meta_data->>'display_name',
          NEW.raw_user_meta_data->>'full_name',
          split_part(COALESCE(NEW.email, ''), '@', 1)
        )
      ),
      ''
    )
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- Backfill any pre-existing auth.users rows missing a profile
INSERT INTO public.profiles (id, display_name)
SELECT
  id,
  NULLIF(
    TRIM(
      COALESCE(
        raw_user_meta_data->>'display_name',
        raw_user_meta_data->>'full_name',
        split_part(COALESCE(email, ''), '@', 1)
      )
    ),
    ''
  )
FROM auth.users
ON CONFLICT (id) DO NOTHING;

-- 3. Row Level Security on public.profiles (owner-only access)
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS profiles_owner_select ON public.profiles;
CREATE POLICY profiles_owner_select ON public.profiles
  FOR SELECT TO authenticated
  USING (auth.uid() = id);

DROP POLICY IF EXISTS profiles_owner_insert ON public.profiles;
CREATE POLICY profiles_owner_insert ON public.profiles
  FOR INSERT TO authenticated
  WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS profiles_owner_update ON public.profiles;
CREATE POLICY profiles_owner_update ON public.profiles
  FOR UPDATE TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS profiles_owner_delete ON public.profiles;
CREATE POLICY profiles_owner_delete ON public.profiles
  FOR DELETE TO authenticated
  USING (auth.uid() = id);

REVOKE ALL ON public.profiles FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.profiles TO authenticated;

-- 4. Private Supabase Storage bucket and owner-scoped RLS for avatars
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
EXCEPTION
  WHEN insufficient_privilege THEN
    RAISE NOTICE 'Storage policy creation requires project owner privileges in Dashboard SQL Editor.';
END $$;

NOTIFY pgrst, 'reload schema';
