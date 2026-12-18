# HabitFlow — Supabase Configuration & Migrations

This directory holds version-controlled Supabase configuration, PostgreSQL migrations, RLS policies, indexes, and optional Edge Functions for **HabitFlow**.

## Current Phase Status

- **Phase 0 (Complete):** Directory structure and workflow documentation initialized. No tables or RLS policies have been deployed yet.
- **Phase 1 (Next):** Authentication setup, `profiles` table migration, RLS policies, and private `avatars` Storage bucket policies.
- **Phase 4 (Planned):** Full cloud schema (`user_preferences`, `categories`, `routines`, `habits`, `habit_logs`, `goals`, `goal_habits`, `reminders`, `achievements`, `sync_operations`), indexes, idempotency ledger, and two-user RLS verification.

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

Or run each numbered SQL file under `supabase/migrations/` in chronological order in **Supabase Dashboard → SQL Editor**.
