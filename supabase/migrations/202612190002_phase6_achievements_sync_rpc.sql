-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Phase 6 Migration: Achievements Sync Support in apply_sync_operation
-- Additive, idempotent migration extending Phase 4 RPC with `achievement` push.
-- Run after 202612180001 and 202612190001 in Supabase Dashboard SQL Editor.
-- ─────────────────────────────────────────────────────────────────────────────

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

    WHEN 'achievement' THEN
      INSERT INTO public.achievements (
        id, user_id, achievement_key, earned_at, metadata, created_at, updated_at
      ) VALUES (
        p_entity_id,
        v_uid,
        p_payload->>'achievement_key',
        COALESCE(NULLIF(p_payload->>'earned_at', '')::timestamptz, NOW()),
        COALESCE(p_payload->'metadata', '{}'::jsonb),
        COALESCE(NULLIF(p_payload->>'created_at', '')::timestamptz, NOW()),
        NOW()
      )
      ON CONFLICT (user_id, achievement_key) DO UPDATE
         SET earned_at = LEAST(achievements.earned_at, EXCLUDED.earned_at),
             metadata = EXCLUDED.metadata,
             updated_at = NOW()
       WHERE achievements.user_id = v_uid
       RETURNING to_jsonb(achievements) INTO v_saved_json;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Achievement belongs to another account.' USING ERRCODE = '42501';
      END IF;
      v_saved_ver := NULL;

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
