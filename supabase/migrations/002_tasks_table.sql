-- ─────────────────────────────────────────────────────────────────────────────
-- HabitFlow — Migration 002: Tasks Table & RLS Policies
-- Run in: Supabase Dashboard → SQL Editor → New Query
-- Safe to re-run (idempotent).
-- ─────────────────────────────────────────────────────────────────────────────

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
  is_deleted   BOOLEAN     NOT NULL DEFAULT FALSE
);

CREATE INDEX IF NOT EXISTS idx_tasks_user_status_due
  ON public.tasks(user_id, status, due_on);

CREATE INDEX IF NOT EXISTS idx_tasks_user_updated
  ON public.tasks(user_id, updated_at);

DROP TRIGGER IF EXISTS tasks_set_updated_at ON public.tasks;
CREATE TRIGGER tasks_set_updated_at
  BEFORE UPDATE ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS tasks_owner_select ON public.tasks;
CREATE POLICY tasks_owner_select ON public.tasks
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS tasks_owner_insert ON public.tasks;
CREATE POLICY tasks_owner_insert ON public.tasks
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS tasks_owner_update ON public.tasks;
CREATE POLICY tasks_owner_update ON public.tasks
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS tasks_owner_delete ON public.tasks;
CREATE POLICY tasks_owner_delete ON public.tasks
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

REVOKE ALL ON public.tasks FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.tasks TO authenticated;
