# HabitFlow — Supabase Configuration & Migrations

This directory holds version-controlled Supabase configuration, PostgreSQL migrations, RLS policies, indexes, and optional Edge Functions for **HabitFlow**.

## Current Phase Status

- **Phase 0 (Complete):** Directory structure and workflow documentation initialized.
- **Phase 1 (Complete):** `202612180001_phase1_profiles_and_storage.sql` — creates `public.profiles`, `handle_new_user()` trigger, strict owner-only RLS (`auth.uid() = id`), and the private `avatars` Storage bucket with path-scoped policies (`<user_id>/...`).
- **Phase 4:** `202612190001_phase4_sync_schema_and_rls.sql` — creates `user_preferences`, `categories`, `routines`, `habits`, `habit_logs`, `goals`, `goal_habits`, `reminders`, `achievements`, and `sync_operations` idempotency ledger, composite indexes, owner/FK RLS policies, and the `public.apply_sync_operation` RPC.
- **Phase 6 (Current):** `202612190002_phase6_achievements_sync_rpc.sql` — extends `public.apply_sync_operation` to handle idempotent `achievement` upserts alongside `goal`, `goal_habit`, `reminder`, and `user_preferences`.

## Client Configuration (Security Rules)

1. Copy `.env.example` at the repository root to `.env.development` (ignored by Git).
2. Populate only public client keys:
   - `SUPABASE_URL`
   - `SUPABASE_PUBLISHABLE_KEY`
3. Never commit `.env*` files (other than `.env.example`) or put `service_role` / `sb_secret_*` keys or database passwords in Flutter client code.

## Applying Migrations

When Supabase CLI is linked to your development or production project:

```bash
supabase link --project-ref <your-project-ref>
supabase db push
```

Or run each numbered SQL file under `supabase/migrations/` in chronological order in **Supabase Dashboard → SQL Editor**:

1. `supabase/migrations/202612180001_phase1_profiles_and_storage.sql`
2. `supabase/migrations/202612190001_phase4_sync_schema_and_rls.sql`
3. `supabase/migrations/202612190002_phase6_achievements_sync_rpc.sql`

## Verifying Phase 1 & Phase 4 RLS

Verify with two separate user accounts (User A and User B):
- User A can `SELECT`, `INSERT`, `UPDATE`, and call `apply_sync_operation` only for their own `user_id` (`auth.uid()`).
- User A cannot read, mutate, or reference User B's `profiles`, `categories`, `routines`, `habits`, `habit_logs`, `goals`, `goal_habits`, `reminders`, `achievements`, `sync_operations`, or files inside `avatars/<user_b_id>/`.
- Unauthenticated `anon` requests to all tables and sync RPC functions are denied.

## Phase 7 Edge Function (`delete-account`)

Account deletion requires `auth.admin.deleteUser` and therefore runs strictly on the server inside `supabase/functions/delete-account/index.ts` using Supabase Edge Runtime's `SUPABASE_SERVICE_ROLE_KEY` secret (never placed in Flutter source code).

Deploy with Supabase CLI:

```bash
supabase functions deploy delete-account
```

The Flutter Settings screen verifies the user's `"DELETE"` confirmation, invokes `delete-account` with the active bearer session, removes local SQLite/profile caches, and signs out cleanly.
