# HabitFlow — Project Status

**Last updated:** 2026-12-19  
**Current Phase:** Phase 4 — Supabase Schema and Synchronization (Implemented & Verified)  
**Next Phase:** Phase 5 — Calendar and Analytics

---

## Environment & Toolchain Check

| Component | Status | Notes |
|---|---|---|
| Flutter SDK | Ready (`3.50.1`, stable) | `C:\src\flutter\flutter` |
| Dart SDK | Ready (`3.14.0`, windows_x64) | Verified |
| Windows Desktop | Ready | Visual Studio Community 2026 (18.12.1), Windows 10 SDK `10.0.26100.0` |
| Supabase Client Config | Configured (`.env.development`, gitignored) | `SupabaseClientService.initializeIfConfigured` verified |
| Phase 1 Cloud Schema | Applied & RLS verified (`42501` for `anon`) | `public.profiles` live in Supabase |
| Phase 4 Cloud Schema | Migration authored (`202612190001`), ready to apply in Dashboard | Run `202612190001_phase4_sync_schema_and_rls.sql` in SQL Editor |
| Local SQLite Engine | Ready (`drift 2.36.0`, `drift_flutter 0.3.1`, `sqlite3 3.9.3`) | Schema v2, 13 tables, 5 DAOs, build hooks verified |
| Android Toolchain | Missing SDK locally | `android/` configured; requires Android Studio/SDK to compile APK/AAB |
| iOS Toolchain | Scaffolded only | `ios/` configured (`IPHONEOS_DEPLOYMENT_TARGET = 15.0`); requires macOS + Xcode |
| Supabase CLI | Not in PATH | Apply SQL migrations via Supabase Dashboard SQL Editor or CLI after install |

---

## Phase Progress

- [x] **Phase 0 — Project Foundation**
- [x] **Phase 1 — Authentication and Profile**
  - Live `profiles` table + RLS verified (`anon` access denied `42501`).
- [x] **Phase 2 — Local-First Database Foundation**
  - Defined 13 Drift SQLite tables (`local_profiles`, `user_preferences`, `categories`, `routines`, `habits`, `habit_logs`, `goals`, `goal_habits`, `reminders`, `achievements`, `outbox_operations`, `sync_metadata`, `conflict_records`) with indexes and foreign-key enforcement (`PRAGMA foreign_keys = ON`).
  - Implemented explicit schema versioning (`schemaVersion = 2`) with `v1 → v2` migration and `DatabaseBackupService` pre-upgrade SQLite `.sqlite.bak` backups.
  - Implemented local repositories (`DriftHabitRepository`, `DriftCategoryRepository`, `DriftRoutineRepository`, `DriftGoalRepository`, `DriftPreferencesRepository`, `DriftOutboxRepository`, `DriftProfileCache`) with atomic entity + durable outbox transactions (`operation_id` UUIDs) and typed `LocalDatabaseFailure` error handling.
  - Added strict per-account (`user_id`) isolation across reactive Riverpod streams, outbox-guarded sign-out & local cache clearing, and live Settings SQLite/Outbox Diagnostics.
  - Verified with 33 passing unit and widget tests including restart persistence, `v1 → v2` migration + backup, FK ownership validation, and multi-account isolation.
- [x] **Phase 3 — Habit Management and Today Dashboard**
  - Added IANA timezone-aware date math (`LocalDateService` via `timezone 0.11.2`) converting UTC event timestamps safely into local `YYYY-MM-DD` calendar dates.
  - Built pure-Dart `ScheduleEngine` supporting `everyDay`, `selectedWeekdays`, `everyNDays`, `everyNWeeks`, `timesPerWeek`, `timesPerMonth`, `startDate`/`endDate`, rest weekdays, and human-readable summaries.
  - Built `HabitProgressCalculator` evaluating `boolean`, `count`, `duration`, `measurement`, and `limit` habits plus schedule-aware streak calculations, rest days, and skipped check-ins.
  - Built offline-first Today Dashboard (`OverviewScreen`, `todayDashboardProvider`, `HabitCheckinCard`) with completion percentage, weekly preview strip, Routine/Category grouping toggle, interactive check-ins (`Mark Done`, `+1`, numeric entry modal, live stopwatch duration timer), Undo support, and empty/rest/all-done states.
  - Built full Habit Management (`MyHabitsScreen`, `HabitEditorScreen`, `HabitDetailScreen`, inline Categories manager, editable check-in history) and Routines Management (`RoutinesScreen`, `showRoutineFormDialog`, up/down routine and habit reordering, unassigned habit assignment).
  - Verified with 43 passing tests (unit schedule/streak tests + offline widget flows) and debug Windows build.
- [x] **Phase 4 — Supabase Schema and Synchronization**
  - Authored idempotent cloud migration `supabase/migrations/202612190001_phase4_sync_schema_and_rls.sql` provisioning `user_preferences`, `categories`, `routines`, `habits`, `habit_logs`, `goals`, `goal_habits`, `reminders`, `achievements`, and `sync_operations`, composite indexes, strict owner/FK RLS policies, and `public.apply_sync_operation` RPC.
  - Implemented `DatabaseSyncLock`, `SyncRetryPolicy` (exponential backoff with jitter + transient/auth/permanent error classification), `PushSyncEngine`, `PullSyncEngine` (paginated keyset pulls preserving pending local mutations), `ConflictResolver` (auto-converge, safe non-overlapping merge, explicit `conflict_records`), `SyncManager`, and `SyncController` (`connectivity_plus 7.3.2` + app startup/resume/debounce triggers).
  - Wired live sync status indicators, **Sync Now**, **Full Reconciliation**, **Retry Failed**, Outbox Inspector, and **Keep Local / Use Cloud / Auto-Merge** conflict resolution UI into Overview and Settings.
  - Verified with 51 passing tests (including multi-device push/pull, tombstones, timeout deduplication, conflicts, pagination, auth expiry, and two-user isolation) and Windows release build.
- [ ] **Phase 5 — Calendar and Analytics** *(Next)*
- [ ] **Phase 6 — Goals, Reminders, and Achievements**
- [ ] **Phase 7 — Cross-Platform Polish and Production Readiness**

---

## Known Issues / Pending Actions

1. **Apply Phase 4 Supabase SQL Migration:** Paste and run `supabase/migrations/202612190001_phase4_sync_schema_and_rls.sql` in **Supabase Dashboard → SQL Editor** so live cloud push/pull sync and two-user RLS are active on the cloud project.
2. **Android SDK Not Installed Locally:** `flutter doctor` reported `Unable to locate Android SDK`; Android builds remain uncompiled on this machine until Android SDK is configured.
3. **iOS Toolchain:** Requires macOS + Xcode for native iOS builds.
