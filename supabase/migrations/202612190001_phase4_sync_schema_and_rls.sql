-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Phase 4 Migration: Sync Schema, Indexes, RLS, Idempotency & RPC
-- Aligns with HabitFlow_Flutter_Full_Project_Specification_v2.md (§10, §11)
-- Safe to re-run (idempotent). Run after Phase 1 migration.
-- ─────────────────────────────────────────────────────────────────────────────

-- 1. User Preferences (one row per authenticated user)
CREATE TABLE IF NOT EXISTS public.user_preferences (
  id                   UUID        PRIMARY KEY,
  user_id              UUID        NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
  theme                TEXT        NOT NULL DEFAULT 'system' CHECK (theme IN ('system', 'light', 'dark')),
  date_format          TEXT        NOT NULL DEFAULT 'MMM d, y',
  time_format          TEXT        NOT NULL DEFAULT '12h',
  notifications_enabled BOOLEAN    NOT NULL DEFAULT TRUE,
  quiet_hours          TEXT,
  daily_review_time    TEXT,
  gamification_enabled BOOLEAN     NOT NULL DEFAULT FALSE,
  version              BIGINT      NOT NULL DEFAULT 1,
  created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_preferences_user_updated
  ON public.user_preferences (user_id, updated_at);

DROP TRIGGER IF EXISTS user_preferences_set_updated_at ON public.user_preferences;
CREATE TRIGGER user_preferences_set_updated_at
  BEFORE UPDATE ON public.user_preferences
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 2. Categories
CREATE TABLE IF NOT EXISTS public.categories (
  id         UUID        PRIMARY KEY,
  user_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name       TEXT        NOT NULL CHECK (char_length(trim(name)) BETWEEN 1 AND 80),
  icon       TEXT        NOT NULL DEFAULT 'folder',
  color      BIGINT      NOT NULL,
  sort_order INTEGER     NOT NULL DEFAULT 0,
  version    BIGINT      NOT NULL DEFAULT 1,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_categories_user_updated
  ON public.categories (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_categories_user_deleted
  ON public.categories (user_id, deleted_at);

DROP TRIGGER IF EXISTS categories_set_updated_at ON public.categories;
CREATE TRIGGER categories_set_updated_at
  BEFORE UPDATE ON public.categories
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 3. Routines
CREATE TABLE IF NOT EXISTS public.routines (
  id          UUID        PRIMARY KEY,
  user_id     UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name        TEXT        NOT NULL CHECK (char_length(trim(name)) BETWEEN 1 AND 80),
  description TEXT,
  time_of_day TEXT        NOT NULL DEFAULT 'anytime' CHECK (time_of_day IN ('morning', 'afternoon', 'evening', 'anytime', 'custom')),
  sort_order  INTEGER     NOT NULL DEFAULT 0,
  version     BIGINT      NOT NULL DEFAULT 1,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at  TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_routines_user_updated
  ON public.routines (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_routines_user_deleted
  ON public.routines (user_id, deleted_at);

DROP TRIGGER IF EXISTS routines_set_updated_at ON public.routines;
CREATE TRIGGER routines_set_updated_at
  BEFORE UPDATE ON public.routines
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 4. Habits
CREATE TABLE IF NOT EXISTS public.habits (
  id                  UUID             PRIMARY KEY,
  user_id             UUID             NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  category_id         UUID             REFERENCES public.categories(id) ON DELETE SET NULL,
  routine_id          UUID             REFERENCES public.routines(id) ON DELETE SET NULL,
  name                TEXT             NOT NULL CHECK (char_length(trim(name)) BETWEEN 1 AND 100),
  description         TEXT,
  icon                TEXT             NOT NULL DEFAULT 'check_circle',
  color               BIGINT           NOT NULL,
  habit_type          TEXT             NOT NULL CHECK (habit_type IN ('boolean', 'count', 'duration', 'measurement', 'limit')),
  behavior_direction  TEXT             NOT NULL DEFAULT 'positive' CHECK (behavior_direction IN ('positive', 'negative')),
  schedule_json       JSONB            NOT NULL,
  target_value        DOUBLE PRECISION,
  unit                TEXT,
  daily_limit         DOUBLE PRECISION,
  allow_multiple_logs BOOLEAN          NOT NULL DEFAULT FALSE,
  start_date          DATE             NOT NULL,
  end_date            DATE,
  reminder_config     TEXT,
  notes               TEXT,
  is_active           BOOLEAN          NOT NULL DEFAULT TRUE,
  sort_order          INTEGER          NOT NULL DEFAULT 0,
  version             BIGINT           NOT NULL DEFAULT 1,
  created_at          TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
  deleted_at          TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_habits_user_updated
  ON public.habits (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_habits_user_deleted
  ON public.habits (user_id, deleted_at);
CREATE INDEX IF NOT EXISTS idx_habits_category_id
  ON public.habits (category_id);
CREATE INDEX IF NOT EXISTS idx_habits_routine_id
  ON public.habits (routine_id);

DROP TRIGGER IF EXISTS habits_set_updated_at ON public.habits;
CREATE TRIGGER habits_set_updated_at
  BEFORE UPDATE ON public.habits
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 5. Habit Logs
CREATE TABLE IF NOT EXISTS public.habit_logs (
  id               UUID             PRIMARY KEY,
  user_id          UUID             NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  habit_id         UUID             NOT NULL REFERENCES public.habits(id) ON DELETE CASCADE,
  local_date       DATE             NOT NULL,
  value_numeric    DOUBLE PRECISION CHECK (value_numeric IS NULL OR value_numeric >= 0),
  duration_seconds INTEGER          CHECK (duration_seconds IS NULL OR duration_seconds >= 0),
  is_completed     BOOLEAN          NOT NULL DEFAULT FALSE,
  is_skipped       BOOLEAN          NOT NULL DEFAULT FALSE,
  note             TEXT,
  occurred_at      TIMESTAMPTZ      NOT NULL,
  operation_id     UUID,
  version          BIGINT           NOT NULL DEFAULT 1,
  created_at       TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
  deleted_at       TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_habit_logs_user_date
  ON public.habit_logs (user_id, local_date);
CREATE INDEX IF NOT EXISTS idx_habit_logs_user_habit_date
  ON public.habit_logs (user_id, habit_id, local_date);
CREATE INDEX IF NOT EXISTS idx_habit_logs_user_updated
  ON public.habit_logs (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_habit_logs_user_deleted
  ON public.habit_logs (user_id, deleted_at);
CREATE INDEX IF NOT EXISTS idx_habit_logs_habit_id
  ON public.habit_logs (habit_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_habit_logs_user_operation_unique
  ON public.habit_logs (user_id, operation_id)
  WHERE operation_id IS NOT NULL;

DROP TRIGGER IF EXISTS habit_logs_set_updated_at ON public.habit_logs;
CREATE TRIGGER habit_logs_set_updated_at
  BEFORE UPDATE ON public.habit_logs
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 6. Goals
CREATE TABLE IF NOT EXISTS public.goals (
  id           UUID             PRIMARY KEY,
  user_id      UUID             NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title        TEXT             NOT NULL CHECK (char_length(trim(title)) BETWEEN 1 AND 120),
  description  TEXT,
  target_value DOUBLE PRECISION NOT NULL CHECK (target_value > 0),
  unit         TEXT             NOT NULL,
  start_date   DATE             NOT NULL,
  due_date     DATE,
  status       TEXT             NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed', 'paused', 'archived')),
  version      BIGINT           NOT NULL DEFAULT 1,
  created_at   TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ      NOT NULL DEFAULT NOW(),
  deleted_at   TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_goals_user_updated
  ON public.goals (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_goals_user_deleted
  ON public.goals (user_id, deleted_at);

DROP TRIGGER IF EXISTS goals_set_updated_at ON public.goals;
CREATE TRIGGER goals_set_updated_at
  BEFORE UPDATE ON public.goals
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 7. Goal-Habit Links
CREATE TABLE IF NOT EXISTS public.goal_habits (
  id         UUID        PRIMARY KEY,
  user_id    UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  goal_id    UUID        NOT NULL REFERENCES public.goals(id) ON DELETE CASCADE,
  habit_id   UUID        NOT NULL REFERENCES public.habits(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_goal_habits_user_updated
  ON public.goal_habits (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_goal_habits_goal_id
  ON public.goal_habits (goal_id);
CREATE INDEX IF NOT EXISTS idx_goal_habits_habit_id
  ON public.goal_habits (habit_id);

DROP TRIGGER IF EXISTS goal_habits_set_updated_at ON public.goal_habits;
CREATE TRIGGER goal_habits_set_updated_at
  BEFORE UPDATE ON public.goal_habits
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 8. Reminders (schema provisioned in Phase 4 for Phase 6 client integration)
CREATE TABLE IF NOT EXISTS public.reminders (
  id            UUID        PRIMARY KEY,
  user_id       UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  habit_id      UUID        NOT NULL REFERENCES public.habits(id) ON DELETE CASCADE,
  reminder_time TEXT        NOT NULL,
  timezone      TEXT        NOT NULL DEFAULT 'UTC',
  days_of_week  JSONB       NOT NULL DEFAULT '[]'::jsonb,
  enabled       BOOLEAN     NOT NULL DEFAULT TRUE,
  version       BIGINT      NOT NULL DEFAULT 1,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at    TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_reminders_user_updated
  ON public.reminders (user_id, updated_at);
CREATE INDEX IF NOT EXISTS idx_reminders_habit_id
  ON public.reminders (habit_id);

DROP TRIGGER IF EXISTS reminders_set_updated_at ON public.reminders;
CREATE TRIGGER reminders_set_updated_at
  BEFORE UPDATE ON public.reminders
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 9. Achievements
CREATE TABLE IF NOT EXISTS public.achievements (
  id              UUID        PRIMARY KEY,
  user_id         UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  achievement_key TEXT        NOT NULL,
  earned_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  metadata        JSONB       NOT NULL DEFAULT '{}'::jsonb,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, achievement_key)
);

CREATE INDEX IF NOT EXISTS idx_achievements_user_updated
  ON public.achievements (user_id, updated_at);

DROP TRIGGER IF EXISTS achievements_set_updated_at ON public.achievements;
CREATE TRIGGER achievements_set_updated_at
  BEFORE UPDATE ON public.achievements
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 10. Server-side Idempotency Ledger (§11.2)
CREATE TABLE IF NOT EXISTS public.sync_operations (
  id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID        NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  operation_id   UUID        NOT NULL,
  entity_type    TEXT        NOT NULL,
  entity_id      UUID        NOT NULL,
  operation_type TEXT        NOT NULL,
  result         TEXT        NOT NULL,
  response_json  JSONB,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (user_id, operation_id)
);

CREATE INDEX IF NOT EXISTS idx_sync_operations_user_created
  ON public.sync_operations (user_id, created_at DESC);

-- 11. Strict Row Level Security & Foreign-Key Ownership Policies (§11.3)
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'user_preferences',
    'categories',
    'routines',
    'habits',
    'habit_logs',
    'goals',
    'goal_habits',
    'reminders',
    'achievements',
    'sync_operations'
  ]
  LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl);
    EXECUTE format('REVOKE ALL ON public.%I FROM anon', tbl);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON public.%I TO authenticated', tbl);
  END LOOP;
END $$;

-- Standard owner-only policies for root user-owned tables
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'user_preferences',
    'categories',
    'routines',
    'goals',
    'achievements',
    'sync_operations'
  ]
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', tbl || '_owner_select', tbl);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (auth.uid() = user_id)', tbl || '_owner_select', tbl);

    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', tbl || '_owner_insert', tbl);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id)', tbl || '_owner_insert', tbl);

    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', tbl || '_owner_update', tbl);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id)', tbl || '_owner_update', tbl);

    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', tbl || '_owner_delete', tbl);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (auth.uid() = user_id)', tbl || '_owner_delete', tbl);
  END LOOP;
END $$;

-- Habits RLS also prevents referencing another user's category_id or routine_id
DROP POLICY IF EXISTS habits_owner_select ON public.habits;
CREATE POLICY habits_owner_select ON public.habits
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS habits_owner_insert ON public.habits;
CREATE POLICY habits_owner_insert ON public.habits
  FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND (category_id IS NULL OR EXISTS (SELECT 1 FROM public.categories c WHERE c.id = category_id AND c.user_id = auth.uid()))
    AND (routine_id IS NULL OR EXISTS (SELECT 1 FROM public.routines r WHERE r.id = routine_id AND r.user_id = auth.uid()))
  );

DROP POLICY IF EXISTS habits_owner_update ON public.habits;
CREATE POLICY habits_owner_update ON public.habits
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND (category_id IS NULL OR EXISTS (SELECT 1 FROM public.categories c WHERE c.id = category_id AND c.user_id = auth.uid()))
    AND (routine_id IS NULL OR EXISTS (SELECT 1 FROM public.routines r WHERE r.id = routine_id AND r.user_id = auth.uid()))
  );

DROP POLICY IF EXISTS habits_owner_delete ON public.habits;
CREATE POLICY habits_owner_delete ON public.habits
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- Habit logs RLS enforces ownership on parent habit_id
DROP POLICY IF EXISTS habit_logs_owner_select ON public.habit_logs;
CREATE POLICY habit_logs_owner_select ON public.habit_logs
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS habit_logs_owner_insert ON public.habit_logs;
CREATE POLICY habit_logs_owner_insert ON public.habit_logs
  FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.habits h WHERE h.id = habit_id AND h.user_id = auth.uid())
  );

DROP POLICY IF EXISTS habit_logs_owner_update ON public.habit_logs;
CREATE POLICY habit_logs_owner_update ON public.habit_logs
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.habits h WHERE h.id = habit_id AND h.user_id = auth.uid())
  );

DROP POLICY IF EXISTS habit_logs_owner_delete ON public.habit_logs;
CREATE POLICY habit_logs_owner_delete ON public.habit_logs
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- Goal habits RLS enforces ownership on both goal_id and habit_id
DROP POLICY IF EXISTS goal_habits_owner_select ON public.goal_habits;
CREATE POLICY goal_habits_owner_select ON public.goal_habits
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS goal_habits_owner_insert ON public.goal_habits;
CREATE POLICY goal_habits_owner_insert ON public.goal_habits
  FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.goals g WHERE g.id = goal_id AND g.user_id = auth.uid())
    AND EXISTS (SELECT 1 FROM public.habits h WHERE h.id = habit_id AND h.user_id = auth.uid())
  );

DROP POLICY IF EXISTS goal_habits_owner_update ON public.goal_habits;
CREATE POLICY goal_habits_owner_update ON public.goal_habits
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.goals g WHERE g.id = goal_id AND g.user_id = auth.uid())
    AND EXISTS (SELECT 1 FROM public.habits h WHERE h.id = habit_id AND h.user_id = auth.uid())
  );

DROP POLICY IF EXISTS goal_habits_owner_delete ON public.goal_habits;
CREATE POLICY goal_habits_owner_delete ON public.goal_habits
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- Reminders RLS enforces ownership on parent habit_id
DROP POLICY IF EXISTS reminders_owner_select ON public.reminders;
CREATE POLICY reminders_owner_select ON public.reminders
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS reminders_owner_insert ON public.reminders;
CREATE POLICY reminders_owner_insert ON public.reminders
  FOR INSERT TO authenticated
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.habits h WHERE h.id = habit_id AND h.user_id = auth.uid())
  );

DROP POLICY IF EXISTS reminders_owner_update ON public.reminders;
CREATE POLICY reminders_owner_update ON public.reminders
  FOR UPDATE TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (
    auth.uid() = user_id
    AND EXISTS (SELECT 1 FROM public.habits h WHERE h.id = habit_id AND h.user_id = auth.uid())
  );

DROP POLICY IF EXISTS reminders_owner_delete ON public.reminders;
CREATE POLICY reminders_owner_delete ON public.reminders
  FOR DELETE TO authenticated USING (auth.uid() = user_id);

-- 12. Idempotent Optimistic-Concurrency Sync RPC (SECURITY INVOKER)
CREATE OR REPLACE FUNCTION public.apply_sync_operation(
  p_operation_id        UUID,
  p_entity_type         TEXT,
  p_entity_id           UUID,
  p_operation_type      TEXT,
  p_payload             JSONB,
  p_base_server_version BIGINT DEFAULT NULL,
  p_force_overwrite     BOOLEAN DEFAULT FALSE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_uid           UUID := auth.uid();
  v_op_type       TEXT := UPPER(COALESCE(p_operation_type, 'UPDATE'));
  v_op_result     TEXT;
  v_op_response   JSONB;
  v_existing_json JSONB;
  v_existing_ver  BIGINT;
  v_saved_json    JSONB;
  v_saved_ver     BIGINT;
  v_cat_id        UUID;
  v_routine_id    UUID;
  v_habit_id      UUID;
  v_goal_id       UUID;
  v_deleted_at    TIMESTAMPTZ;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required for sync operations.' USING ERRCODE = '42501';
  END IF;

  IF p_payload IS NULL OR (p_payload->>'user_id') IS DISTINCT FROM v_uid::text THEN
    RAISE EXCEPTION 'Entity ownership verification failed.' USING ERRCODE = '42501';
  END IF;

  -- Idempotency lookup: safe retry returns exact prior commit result.
  SELECT result, response_json
    INTO v_op_result, v_op_response
    FROM public.sync_operations
   WHERE user_id = v_uid
     AND operation_id = p_operation_id;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'status', 'duplicate_noop',
      'server_version', NULLIF(v_op_response->>'version', '')::bigint,
      'server_row', v_op_response
    );
  END IF;

  v_deleted_at := NULLIF(p_payload->>'deleted_at', '')::timestamptz;
  IF v_op_type = 'DELETE' AND v_deleted_at IS NULL THEN
    v_deleted_at := NOW();
  END IF;

  CASE p_entity_type
    WHEN 'user_preferences' THEN
      SELECT to_jsonb(t), t.version
        INTO v_existing_json, v_existing_ver
        FROM public.user_preferences t
       WHERE t.user_id = v_uid;

      IF FOUND AND NOT p_force_overwrite THEN
        IF p_base_server_version IS NULL OR v_existing_ver <> p_base_server_version THEN
          RETURN jsonb_build_object(
            'status', 'conflict',
            'server_version', v_existing_ver,
            'server_row', v_existing_json
          );
        END IF;
      END IF;

      v_saved_ver := CASE
        WHEN v_existing_ver IS NOT NULL THEN v_existing_ver + 1
        ELSE GREATEST(COALESCE(NULLIF(p_payload->>'version', '')::bigint, 1), 1)
      END;

      IF v_existing_json IS NOT NULL THEN
        UPDATE public.user_preferences
           SET theme = COALESCE(NULLIF(p_payload->>'theme', ''), 'system'),
               date_format = COALESCE(NULLIF(p_payload->>'date_format', ''), 'MMM d, y'),
               time_format = COALESCE(NULLIF(p_payload->>'time_format', ''), '12h'),
               notifications_enabled = COALESCE((p_payload->>'notifications_enabled')::boolean, TRUE),
               quiet_hours = p_payload->>'quiet_hours',
               daily_review_time = p_payload->>'daily_review_time',
               gamification_enabled = COALESCE((p_payload->>'gamification_enabled')::boolean, FALSE),
               version = v_saved_ver,
               updated_at = NOW()
         WHERE user_id = v_uid
         RETURNING to_jsonb(user_preferences), version INTO v_saved_json, v_saved_ver;
      ELSE
        INSERT INTO public.user_preferences (
          id, user_id, theme, date_format, time_format, notifications_enabled,
          quiet_hours, daily_review_time, gamification_enabled, version, created_at, updated_at
        ) VALUES (
          p_entity_id,
          v_uid,
          COALESCE(NULLIF(p_payload->>'theme', ''), 'system'),
          COALESCE(NULLIF(p_payload->>'date_format', ''), 'MMM d, y'),
          COALESCE(NULLIF(p_payload->>'time_format', ''), '12h'),
          COALESCE((p_payload->>'notifications_enabled')::boolean, TRUE),
          p_payload->>'quiet_hours',
          p_payload->>'daily_review_time',
          COALESCE((p_payload->>'gamification_enabled')::boolean, FALSE),
          v_saved_ver,
          COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
          NOW()
        )
        RETURNING to_jsonb(user_preferences), version INTO v_saved_json, v_saved_ver;
      END IF;

    WHEN 'category' THEN
      SELECT to_jsonb(t), t.version
        INTO v_existing_json, v_existing_ver
        FROM public.categories t
       WHERE t.id = p_entity_id AND t.user_id = v_uid;

      IF FOUND AND NOT p_force_overwrite AND v_op_type IN ('UPDATE', 'DELETE') THEN
        IF p_base_server_version IS NOT NULL AND v_existing_ver <> p_base_server_version THEN
          RETURN jsonb_build_object(
            'status', 'conflict',
            'server_version', v_existing_ver,
            'server_row', v_existing_json
          );
        END IF;
      END IF;

      v_saved_ver := CASE
        WHEN FOUND THEN v_existing_ver + 1
        ELSE GREATEST(COALESCE(NULLIF(p_payload->>'version', '')::bigint, 1), 1)
      END;

      INSERT INTO public.categories (
        id, user_id, name, icon, color, sort_order, version, created_at, updated_at, deleted_at
      ) VALUES (
        p_entity_id,
        v_uid,
        p_payload->>'name',
        COALESCE(NULLIF(p_payload->>'icon', ''), 'folder'),
        (p_payload->>'color')::bigint,
        COALESCE((p_payload->>'sort_order')::integer, 0),
        v_saved_ver,
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW(),
        v_deleted_at
      )
      ON CONFLICT (id) DO UPDATE
         SET name = EXCLUDED.name,
             icon = EXCLUDED.icon,
             color = EXCLUDED.color,
             sort_order = EXCLUDED.sort_order,
             version = EXCLUDED.version,
             updated_at = NOW(),
             deleted_at = EXCLUDED.deleted_at
       WHERE categories.user_id = v_uid
       RETURNING to_jsonb(categories), version INTO v_saved_json, v_saved_ver;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Category ID belongs to another account.' USING ERRCODE = '42501';
      END IF;

    WHEN 'routine' THEN
      SELECT to_jsonb(t), t.version
        INTO v_existing_json, v_existing_ver
        FROM public.routines t
       WHERE t.id = p_entity_id AND t.user_id = v_uid;

      IF FOUND AND NOT p_force_overwrite AND v_op_type IN ('UPDATE', 'DELETE') THEN
        IF p_base_server_version IS NOT NULL AND v_existing_ver <> p_base_server_version THEN
          RETURN jsonb_build_object(
            'status', 'conflict',
            'server_version', v_existing_ver,
            'server_row', v_existing_json
          );
        END IF;
      END IF;

      v_saved_ver := CASE
        WHEN FOUND THEN v_existing_ver + 1
        ELSE GREATEST(COALESCE(NULLIF(p_payload->>'version', '')::bigint, 1), 1)
      END;

      INSERT INTO public.routines (
        id, user_id, name, description, time_of_day, sort_order, version, created_at, updated_at, deleted_at
      ) VALUES (
        p_entity_id,
        v_uid,
        p_payload->>'name',
        p_payload->>'description',
        COALESCE(NULLIF(p_payload->>'time_of_day', ''), 'anytime'),
        COALESCE((p_payload->>'sort_order')::integer, 0),
        v_saved_ver,
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW(),
        v_deleted_at
      )
      ON CONFLICT (id) DO UPDATE
         SET name = EXCLUDED.name,
             description = EXCLUDED.description,
             time_of_day = EXCLUDED.time_of_day,
             sort_order = EXCLUDED.sort_order,
             version = EXCLUDED.version,
             updated_at = NOW(),
             deleted_at = EXCLUDED.deleted_at
       WHERE routines.user_id = v_uid
       RETURNING to_jsonb(routines), version INTO v_saved_json, v_saved_ver;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Routine ID belongs to another account.' USING ERRCODE = '42501';
      END IF;

    WHEN 'habit' THEN
      v_cat_id := NULLIF(p_payload->>'category_id', '')::uuid;
      v_routine_id := NULLIF(p_payload->>'routine_id', '')::uuid;

      IF v_cat_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.categories c WHERE c.id = v_cat_id AND c.user_id = v_uid
      ) THEN
        RAISE EXCEPTION 'Category reference invalid for user.' USING ERRCODE = '42501';
      END IF;

      IF v_routine_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.routines r WHERE r.id = v_routine_id AND r.user_id = v_uid
      ) THEN
        RAISE EXCEPTION 'Routine reference invalid for user.' USING ERRCODE = '42501';
      END IF;

      SELECT to_jsonb(t), t.version
        INTO v_existing_json, v_existing_ver
        FROM public.habits t
       WHERE t.id = p_entity_id AND t.user_id = v_uid;

      IF FOUND AND NOT p_force_overwrite AND v_op_type IN ('UPDATE', 'DELETE') THEN
        IF p_base_server_version IS NOT NULL AND v_existing_ver <> p_base_server_version THEN
          RETURN jsonb_build_object(
            'status', 'conflict',
            'server_version', v_existing_ver,
            'server_row', v_existing_json
          );
        END IF;
      END IF;

      v_saved_ver := CASE
        WHEN FOUND THEN v_existing_ver + 1
        ELSE GREATEST(COALESCE(NULLIF(p_payload->>'version', '')::bigint, 1), 1)
      END;

      INSERT INTO public.habits (
        id, user_id, category_id, routine_id, name, description, icon, color,
        habit_type, behavior_direction, schedule_json, target_value, unit,
        daily_limit, allow_multiple_logs, start_date, end_date,
        reminder_config, notes, is_active, sort_order, version,
        created_at, updated_at, deleted_at
      ) VALUES (
        p_entity_id,
        v_uid,
        v_cat_id,
        v_routine_id,
        p_payload->>'name',
        p_payload->>'description',
        COALESCE(NULLIF(p_payload->>'icon', ''), 'check_circle'),
        (p_payload->>'color')::bigint,
        p_payload->>'habit_type',
        COALESCE(NULLIF(p_payload->>'behavior_direction', ''), 'positive'),
        COALESCE(p_payload->'schedule_json', '{"type":"every_day"}'::jsonb),
        NULLIF(p_payload->>'target_value', '')::double precision,
        p_payload->>'unit',
        NULLIF(p_payload->>'daily_limit', '')::double precision,
        COALESCE((p_payload->>'allow_multiple_logs')::boolean, FALSE),
        (p_payload->>'start_date')::date,
        NULLIF(p_payload->>'end_date', '')::date,
        p_payload->>'reminder_config',
        p_payload->>'notes',
        COALESCE((p_payload->>'is_active')::boolean, TRUE),
        COALESCE((p_payload->>'sort_order')::integer, 0),
        v_saved_ver,
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW(),
        v_deleted_at
      )
      ON CONFLICT (id) DO UPDATE
         SET category_id = EXCLUDED.category_id,
             routine_id = EXCLUDED.routine_id,
             name = EXCLUDED.name,
             description = EXCLUDED.description,
             icon = EXCLUDED.icon,
             color = EXCLUDED.color,
             habit_type = EXCLUDED.habit_type,
             behavior_direction = EXCLUDED.behavior_direction,
             schedule_json = EXCLUDED.schedule_json,
             target_value = EXCLUDED.target_value,
             unit = EXCLUDED.unit,
             daily_limit = EXCLUDED.daily_limit,
             allow_multiple_logs = EXCLUDED.allow_multiple_logs,
             start_date = EXCLUDED.start_date,
             end_date = EXCLUDED.end_date,
             reminder_config = EXCLUDED.reminder_config,
             notes = EXCLUDED.notes,
             is_active = EXCLUDED.is_active,
             sort_order = EXCLUDED.sort_order,
             version = EXCLUDED.version,
             updated_at = NOW(),
             deleted_at = EXCLUDED.deleted_at
       WHERE habits.user_id = v_uid
       RETURNING to_jsonb(habits), version INTO v_saved_json, v_saved_ver;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Habit ID belongs to another account.' USING ERRCODE = '42501';
      END IF;

    WHEN 'habit_log' THEN
      v_habit_id := (p_payload->>'habit_id')::uuid;
      IF NOT EXISTS (
        SELECT 1 FROM public.habits h WHERE h.id = v_habit_id AND h.user_id = v_uid
      ) THEN
        RAISE EXCEPTION 'Habit log references missing or foreign habit.' USING ERRCODE = '42501';
      END IF;

      SELECT to_jsonb(t), t.version
        INTO v_existing_json, v_existing_ver
        FROM public.habit_logs t
       WHERE t.id = p_entity_id AND t.user_id = v_uid;

      IF FOUND AND NOT p_force_overwrite AND v_op_type IN ('UPDATE', 'DELETE') THEN
        IF p_base_server_version IS NOT NULL AND v_existing_ver <> p_base_server_version THEN
          RETURN jsonb_build_object(
            'status', 'conflict',
            'server_version', v_existing_ver,
            'server_row', v_existing_json
          );
        END IF;
      END IF;

      v_saved_ver := CASE
        WHEN FOUND THEN v_existing_ver + 1
        ELSE GREATEST(COALESCE(NULLIF(p_payload->>'version', '')::bigint, 1), 1)
      END;

      INSERT INTO public.habit_logs (
        id, user_id, habit_id, local_date, value_numeric, duration_seconds,
        is_completed, is_skipped, note, occurred_at, operation_id,
        version, created_at, updated_at, deleted_at
      ) VALUES (
        p_entity_id,
        v_uid,
        v_habit_id,
        (p_payload->>'local_date')::date,
        NULLIF(p_payload->>'value_numeric', '')::double precision,
        NULLIF(p_payload->>'duration_seconds', '')::integer,
        COALESCE((p_payload->>'is_completed')::boolean, FALSE),
        COALESCE((p_payload->>'is_skipped')::boolean, FALSE),
        p_payload->>'note',
        COALESCE(NULLIF(p_payload->>'occurred_at', '')::timestamptz, NOW()),
        COALESCE(NULLIF(p_payload->>'operation_id', '')::uuid, p_operation_id),
        v_saved_ver,
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW(),
        v_deleted_at
      )
      ON CONFLICT (id) DO UPDATE
         SET local_date = EXCLUDED.local_date,
             value_numeric = EXCLUDED.value_numeric,
             duration_seconds = EXCLUDED.duration_seconds,
             is_completed = EXCLUDED.is_completed,
             is_skipped = EXCLUDED.is_skipped,
             note = EXCLUDED.note,
             occurred_at = EXCLUDED.occurred_at,
             operation_id = EXCLUDED.operation_id,
             version = EXCLUDED.version,
             updated_at = NOW(),
             deleted_at = EXCLUDED.deleted_at
       WHERE habit_logs.user_id = v_uid
       RETURNING to_jsonb(habit_logs), version INTO v_saved_json, v_saved_ver;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Habit log ID belongs to another account.' USING ERRCODE = '42501';
      END IF;

    WHEN 'goal' THEN
      SELECT to_jsonb(t), t.version
        INTO v_existing_json, v_existing_ver
        FROM public.goals t
       WHERE t.id = p_entity_id AND t.user_id = v_uid;

      IF FOUND AND NOT p_force_overwrite AND v_op_type IN ('UPDATE', 'DELETE') THEN
        IF p_base_server_version IS NOT NULL AND v_existing_ver <> p_base_server_version THEN
          RETURN jsonb_build_object(
            'status', 'conflict',
            'server_version', v_existing_ver,
            'server_row', v_existing_json
          );
        END IF;
      END IF;

      v_saved_ver := CASE
        WHEN FOUND THEN v_existing_ver + 1
        ELSE GREATEST(COALESCE(NULLIF(p_payload->>'version', '')::bigint, 1), 1)
      END;

      INSERT INTO public.goals (
        id, user_id, title, description, target_value, unit,
        start_date, due_date, status, version, created_at, updated_at, deleted_at
      ) VALUES (
        p_entity_id,
        v_uid,
        p_payload->>'title',
        p_payload->>'description',
        (p_payload->>'target_value')::double precision,
        p_payload->>'unit',
        (p_payload->>'start_date')::date,
        NULLIF(p_payload->>'due_date', '')::date,
        COALESCE(NULLIF(p_payload->>'status', ''), 'active'),
        v_saved_ver,
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW(),
        v_deleted_at
      )
      ON CONFLICT (id) DO UPDATE
         SET title = EXCLUDED.title,
             description = EXCLUDED.description,
             target_value = EXCLUDED.target_value,
             unit = EXCLUDED.unit,
             start_date = EXCLUDED.start_date,
             due_date = EXCLUDED.due_date,
             status = EXCLUDED.status,
             version = EXCLUDED.version,
             updated_at = NOW(),
             deleted_at = EXCLUDED.deleted_at
       WHERE goals.user_id = v_uid
       RETURNING to_jsonb(goals), version INTO v_saved_json, v_saved_ver;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Goal ID belongs to another account.' USING ERRCODE = '42501';
      END IF;

    WHEN 'goal_habit' THEN
      v_goal_id := (p_payload->>'goal_id')::uuid;
      v_habit_id := (p_payload->>'habit_id')::uuid;

      IF NOT EXISTS (
        SELECT 1 FROM public.goals g WHERE g.id = v_goal_id AND g.user_id = v_uid
      ) OR NOT EXISTS (
        SELECT 1 FROM public.habits h WHERE h.id = v_habit_id AND h.user_id = v_uid
      ) THEN
        RAISE EXCEPTION 'Goal/Habit link ownership invalid.' USING ERRCODE = '42501';
      END IF;

      INSERT INTO public.goal_habits (
        id, user_id, goal_id, habit_id, created_at, updated_at, deleted_at
      ) VALUES (
        p_entity_id,
        v_uid,
        v_goal_id,
        v_habit_id,
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW(),
        v_deleted_at
      )
      ON CONFLICT (id) DO UPDATE
         SET updated_at = NOW(),
             deleted_at = EXCLUDED.deleted_at
       WHERE goal_habits.user_id = v_uid
       RETURNING to_jsonb(goal_habits) INTO v_saved_json;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Goal habit link belongs to another account.' USING ERRCODE = '42501';
      END IF;
      v_saved_ver := NULL;

    WHEN 'reminder' THEN
      v_habit_id := (p_payload->>'habit_id')::uuid;
      IF NOT EXISTS (
        SELECT 1 FROM public.habits h WHERE h.id = v_habit_id AND h.user_id = v_uid
      ) THEN
        RAISE EXCEPTION 'Reminder habit ownership invalid.' USING ERRCODE = '42501';
      END IF;

      SELECT to_jsonb(t), t.version
        INTO v_existing_json, v_existing_ver
        FROM public.reminders t
       WHERE t.id = p_entity_id AND t.user_id = v_uid;

      IF FOUND AND NOT p_force_overwrite AND v_op_type IN ('UPDATE', 'DELETE') THEN
        IF p_base_server_version IS NOT NULL AND v_existing_ver <> p_base_server_version THEN
          RETURN jsonb_build_object(
            'status', 'conflict',
            'server_version', v_existing_ver,
            'server_row', v_existing_json
          );
        END IF;
      END IF;

      v_saved_ver := CASE
        WHEN FOUND THEN v_existing_ver + 1
        ELSE GREATEST(COALESCE(NULLIF(p_payload->>'version', '')::bigint, 1), 1)
      END;

      INSERT INTO public.reminders (
        id, user_id, habit_id, reminder_time, timezone, days_of_week,
        enabled, version, created_at, updated_at, deleted_at
      ) VALUES (
        p_entity_id,
        v_uid,
        v_habit_id,
        p_payload->>'reminder_time',
        COALESCE(NULLIF(p_payload->>'timezone', ''), 'UTC'),
        COALESCE(p_payload->'days_of_week', '[]'::jsonb),
        COALESCE((p_payload->>'enabled')::boolean, TRUE),
        v_saved_ver,
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW(),
        v_deleted_at
      )
      ON CONFLICT (id) DO UPDATE
         SET reminder_time = EXCLUDED.reminder_time,
             timezone = EXCLUDED.timezone,
             days_of_week = EXCLUDED.days_of_week,
             enabled = EXCLUDED.enabled,
             version = EXCLUDED.version,
             updated_at = NOW(),
             deleted_at = EXCLUDED.deleted_at
       WHERE reminders.user_id = v_uid
       RETURNING to_jsonb(reminders), version INTO v_saved_json, v_saved_ver;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Reminder belongs to another account.' USING ERRCODE = '42501';
      END IF;

    ELSE
      RAISE EXCEPTION 'Unsupported sync entity_type: %', p_entity_type USING ERRCODE = '22023';
  END CASE;

  INSERT INTO public.sync_operations (
    user_id, operation_id, entity_type, entity_id, operation_type, result, response_json
  ) VALUES (
    v_uid, p_operation_id, p_entity_type, p_entity_id, p_operation_type, 'applied', v_saved_json
  )
  ON CONFLICT (user_id, operation_id) DO NOTHING;

  RETURN jsonb_build_object(
    'status', 'applied',
    'server_version', v_saved_ver,
    'server_row', v_saved_json
  );
END;
$$;

REVOKE ALL ON FUNCTION public.apply_sync_operation(UUID, TEXT, UUID, TEXT, JSONB, BIGINT, BOOLEAN) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.apply_sync_operation(UUID, TEXT, UUID, TEXT, JSONB, BIGINT, BOOLEAN) FROM anon;
GRANT EXECUTE ON FUNCTION public.apply_sync_operation(UUID, TEXT, UUID, TEXT, JSONB, BIGINT, BOOLEAN) TO authenticated;

NOTIFY pgrst, 'reload schema';
