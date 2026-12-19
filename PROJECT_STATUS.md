# HabitFlow — Project Status

**Last updated:** 2026-12-19  
**Current Phase:** Phase 3 — Habit Management and Today Dashboard (Implemented & Verified)  
**Next Phase:** Phase 4 — Supabase Schema and Synchronization

---

## Environment & Toolchain Check

| Component | Status | Notes |
|---|---|---|
| Flutter SDK | Ready (`3.50.1`, stable) | `C:\src\flutter\flutter` |
| Dart SDK | Ready (`3.14.0`, windows_x64) | Verified |
| Windows Desktop | Ready | Visual Studio Community 2026 (18.12.1), Windows 10 SDK `10.0.26100.0` |
| Supabase Client Config | Configured (`.env.development`, gitignored) | `SupabaseClientService.initializeIfConfigured` verified |
| Phase 1 Cloud Schema | Applied & RLS verified (`42501` for `anon`) | `public.profiles` live in Supabase |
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
- [ ] **Phase 4 — Supabase Schema and Synchronization** *(Next)*
- [ ] **Phase 5 — Calendar and Analytics**
- [ ] **Phase 6 — Goals, Reminders, and Achievements**
- [ ] **Phase 7 — Cross-Platform Polish and Production Readiness**

---

## Known Issues / Pending Actions

1. **Android SDK Not Installed Locally:** `flutter doctor` reported `Unable to locate Android SDK`; Android builds remain uncompiled on this machine until Android SDK is configured.
2. **iOS Toolchain:** Requires macOS + Xcode for native iOS builds.
3. **Git Working Tree State:** Prior v1 files remain as unstaged deletions alongside new v2 files until committed.
