# Changelog

All notable changes to **HabitFlow** will be documented in this file.

## [0.8.0-phase7] — 2026-12-21

### Added
- `workmanager` (`^0.10.10`) best-effort background sync scheduler (`BackgroundSyncService`, `@pragma('vm:entry-point') habitflowBackgroundSyncDispatcher`) for Android & iOS (`Info.plist` `UIBackgroundModes`/`BGTaskSchedulerPermittedIdentifiers`, `AppDelegate.swift` plugin registrant callback), cleanly guarded off on Windows Desktop.
- `file_selector` (`^1.1.0`) integration for picking `habitflow_backup_v1` JSON backup files offline in Settings (`backupJsonFileReaderProvider`).
- `AppDiagnosticsService` (`lib/core/diagnostics/app_diagnostics_service.dart`) with secret/JWT/URL/email sanitization, bounded 100-entry log buffer, global Flutter/PlatformDispatcher error handlers wired in `bootstrap.dart`, safe fallback error widget, and `DiagnosticsCard` UI with clipboard report copy.
- `JsonBackupService` (`lib/services/export/json_backup_service.dart`) providing offline account-scoped JSON backup export and atomic transactional SQLite restore with ownership rebinding and durable outbox enqueueing.
- Server-side `supabase/functions/delete-account/index.ts` Deno Edge Function verifying the caller JWT via `getUser()`, removing private `avatars/<userId>/*` storage objects, and calling `auth.admin.deleteUser` strictly with server-side `SUPABASE_SERVICE_ROLE_KEY`.
- `AccountDeletionController` and `AccountDeletionCard` with explicit `"DELETE"` typed confirmation, optional pre-deletion JSON backup shortcut, failure preservation guarantees, and Settings cleanup (`SectionHeader` heading semantics, removal of placeholder module tiles).
- Release & operational runbook (`docs/PRODUCTION_READINESS.md`), updated `supabase/README.md`, and Phase 7 test suites (`test/unit/phase7_production_readiness_test.dart`, `test/widget/phase7_production_readiness_test.dart`).
- Added portable `resolveInstalledNdkVersion` resolution in `android/app/build.gradle.kts`, verified Android release APK (`66.9MB`) & AAB (`65.1MB`) compilation, and verified cold launch on `Pixel_8_Pro` Android emulator.

## [0.7.0-phase6] — 2026-12-19

### Added
- `flutter_local_notifications` (`^23.2.0` + `flutter_local_notifications_windows ^4.1.0`) dependency with Android manifest notification permissions/receivers (`POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `ScheduledNotificationReceiver`, `ScheduledNotificationBootReceiver`), Android Gradle core library desugaring (`compileSdk = 37`), contextual iOS permission requests, and Windows WinRT toast configuration (`groupName`, single-shot schedule expansion, transparent OS delivery caveats).
- Additive Supabase migration `supabase/migrations/202612190002_phase6_achievements_sync_rpc.sql` adding idempotent `'achievement'` upserts to `public.apply_sync_operation`, plus `SyncLocalStore` acknowledgment support.
- Domain entities (`ReminderEntity`, `AchievementEntity`, `QuietHoursConfig`, updated `UserPreferencesEntity`), `DriftReminderRepository`, `DriftAchievementRepository`, expanded `DriftGoalRepository.watchAllGoalHabitLinks`, and account-scoped Riverpod providers.
- Pure-Dart engines: `GoalProgressCalculator`, `RoutineTemplates` (Study, Fitness, Reading, Hydration, Mindfulness, Sleep with non-overwriting preview), `GamificationEngine` (opt-in positive-only points/levels/badges/custom rewards), and `ReminderPlanner` + `NotificationService` (timezone scheduling, quiet-hours deferral, completed-today suppression, Daily Review reminder, snooze, milestone notifications).
- Full UI & controller layers: `GoalsScreen` & `GoalEditorDialog`, `RoutineTemplatesDialog` in `RoutinesScreen`, `HabitRemindersCard` in `HabitDetailScreen`, `NotificationsSettingsCard` in `SettingsScreen`, `AchievementsScreen`, `OnboardingScreen`, and live router integration in `app_router.dart`.
- Phase 6 unit and widget test suites (`test/unit/goals_templates_reminders_rewards_test.dart`, `test/widget/phase6_goals_templates_reminders_rewards_test.dart`).

## [0.6.0-phase5] — 2026-12-19

### Added
- `fl_chart` (`^1.3.2`) and `share_plus` (`^13.3.1`) dependencies for charts and native CSV sharing.
- Pure-Dart `AnalyticsCalculator` (`lib/domain/services/analytics_calculator.dart`) computing calendar day summaries (never marking today/future dates missed), schedule-aware period completion rates, skipped-day denominator exclusions, `timesPerWeek`/`timesPerMonth` caps, archived-habit exclusion from active aggregates, period-over-period trend deltas, category breakdowns, 52-week consistency heatmaps, Most Consistent / Habits Needing Attention insights, and logged-day metric averages.
- RFC-4180 and formula-injection-safe `CsvExportService` (`lib/services/export/csv_export_service.dart`, `csv_file_writer_io.dart`, `csv_file_writer_stub.dart`) writing Analytics Summary and Check-in History CSVs offline to `HabitFlowExports` with `share_plus` integration.
- Shared `showEditHabitLogDialog` & `computeEditLogValues` widget (`lib/features/habits/presentation/widgets/edit_log_dialog.dart`) reused across Habit Detail and Calendar historical editing.
- `CalendarScreen` & `CalendarFilterController` (`lib/features/calendar/`) featuring Month grid, Week strip, Category/Habit filters, Prev/Next/Today navigation, accessible icon+text markers, and Day Detail panel check-in/edit/skip/undo controls.
- `AnalyticsScreen` & `AnalyticsFilterController` (`lib/features/analytics/`) featuring `fl_chart` `LineChart` & `BarChart`, 52-week heatmap, KPI & timeframe summary cards, Most Consistent & Needing Attention panels, per-habit breakdown table, calculation methodology disclosure, and CSV export/copy actions.
- Live Calendar & Analytics router wiring (`app_router.dart`) and Settings offline CSV export section (`settings_screen.dart`).
- Phase 5 unit and widget tests (`test/unit/analytics_and_csv_test.dart`, `test/widget/calendar_and_analytics_test.dart`).

## [0.5.0-phase4] — 2026-12-19

### Added
- `connectivity_plus` (`^7.3.2`) dependency and lifecycle/connectivity-driven `SyncController` triggering foreground startup, resume, connectivity change hints, periodic checks, and manual syncs.
- Idempotent Phase 4 Supabase migration (`supabase/migrations/202612190001_phase4_sync_schema_and_rls.sql`) creating `user_preferences`, `categories`, `routines`, `habits`, `habit_logs`, `goals`, `goal_habits`, `reminders`, `achievements`, `sync_operations` ledger, indexes, owner + FK RLS policies, and `apply_sync_operation` RPC.
- Complete Dart sync subsystem (`lib/data/sync/*` + `SyncLocalStore`): `DatabaseSyncLock`, `SyncRetryPolicy`, `SupabaseRemoteSyncDataSource`, dependency-ordered `PushSyncEngine`, paginated tombstone-aware `PullSyncEngine`, `ConflictResolver`, and `SyncManager`.
- Extended `OutboxDao`, `OutboxLocalRepository`, and reactive providers (`syncMetadataStreamProvider`, `unresolvedConflictsStreamProvider`, `recentOutboxOperationsProvider`).
- Live sync badges, conflict/session alerts, **Sync Now**, **Full Reconciliation**, **Retry Failed**, Outbox Inspector, and **Keep Local / Use Cloud / Auto-Merge** conflict UI in `OverviewScreen` and `CloudSyncControlCard`.
- Phase 4 multi-device, timeout idempotency, conflict resolution, paginated pull, auth expiry, two-user RLS, and sync UI widget tests (`sync_engine_phase4_test.dart`, `sync_status_and_conflict_ui_test.dart`).

## [0.4.0-phase3] — 2026-12-19

### Added
- `timezone` (`^0.11.2`) dependency and `LocalDateService` for DST-safe UTC-to-IANA local calendar date (`YYYY-MM-DD`) and week/month boundary helpers.
- Pure-Dart `ScheduleEngine` supporting `everyDay`, `selectedWeekdays`, `everyNDays`, `everyNWeeks`, `timesPerWeek`, `timesPerMonth`, `startDate`/`endDate` bounds, and `restWeekdays`.
- Pure-Dart `HabitProgressCalculator` supporting `boolean`, `count`, `duration`, `measurement`, and `limit` habits plus schedule-aware streak computation (daily, N-day, weekday, weekly/monthly frequency targets, rest days, and skipped check-ins).
- Drift DAO & repository extensions (`getLogsForDate`, `watchLogsInRange`, `watchAllLogs`, `reorderHabits`, `reorderRoutines`) plus account-scoped stream/preference providers (`userTimezoneProvider`, `userWeekStartsOnProvider`, `todayLocalDateProvider`, `localAllHabitsStreamProvider`, `localAllLogsStreamProvider`, `habitLogsByIdStreamProvider`).
- Offline-first Today Dashboard (`OverviewScreen`, `TodayDashboardData`, `HabitCheckinCard`) with completion percentage, weekly preview strip, Routine/Category grouping toggle, interactive check-ins (`Mark Done`, `+1`, numeric/note entry, live stopwatch timer), and Undo snackbars.
- Full Habit & Routine management screens (`MyHabitsScreen`, `HabitEditorScreen`, `HabitDetailScreen`, `RoutinesScreen`, `HabitVisualTokens`, lifecycle-safe form dialogs, inline category manager, archive/restore, soft delete with Undo, editable local log history, and keyboard/touch reordering).
- Responsive layout updates (`SectionHeader` `LayoutBuilder` narrow stacking, expanded dropdowns, profile dialog safety).
- Phase 3 unit and widget test suites (`schedule_and_streak_test.dart`, `habit_management_and_dashboard_test.dart`).

## [0.3.0-phase2] — 2026-12-19

### Added
- Drift + SQLite local database (`drift 2.36.0`, `drift_flutter 0.3.1`, `sqlite3 3.9.3`, `drift_dev 2.36.0`, `build_runner 2.17.2`) with 13 tables, foreign keys, and indexes.
- Explicit local schema versioning (`schemaVersion = 2`) with `v1 → v2` column migration and `DatabaseBackupService` pre-upgrade SQLite snapshot backups.
- 5 typed DAOs (`OutboxDao`, `AccountDao`, `OrganizationDao`, `HabitDao`, `GoalDao`) and Drift local repositories (`DriftHabitRepository`, `DriftCategoryRepository`, `DriftRoutineRepository`, `DriftGoalRepository`, `DriftPreferencesRepository`, `DriftOutboxRepository`, `DriftProfileCache`).
- Atomic SQLite transaction guarantees writing entity mutations + durable `outbox_operations` idempotency items together.
- Account-scoped Riverpod stream providers (`localHabitsStreamProvider`, `localCategoriesStreamProvider`, `localRoutinesStreamProvider`, `localGoalsStreamProvider`, `localPreferencesStreamProvider`, `outboxSummaryStreamProvider`, `accountStorageCountsProvider`) and outbox-protected sign-out/cache clearing.
- Live **Local SQLite Database & Outbox** diagnostics panel in Settings and Overview.
- Phase 2 unit and migration tests covering offline CRUD, atomic outbox enqueueing, app restart persistence, `v1 → v2` migration + backup, foreign-key ownership checks, and multi-account isolation.

## [0.2.0-phase1] — 2026-12-19

### Added
- `supabase_flutter` (`^2.18.5`) and `image_picker` (`^1.2.4`) integration with PKCE session persistence.
- `SupabaseClientService` initialization wrapper and sanitized error mapper translating `AuthException`, `PostgrestException`, `StorageException`, and network errors to typed `AppFailure` instances.
- Authentication flow screens (`LoginScreen`, `RegisterScreen`, `VerifyEmailScreen`, `ForgotPasswordScreen`, `ResetPasswordScreen`) and GoRouter session-aware redirects.
- Profile feature (`UserProfile`, `ProfileRepository`, `SupabaseProfileRepository`, account-isolated `SharedPreferencesProfileCache`, `AvatarPickerService`, `ProfileScreen`, `UserAvatar`) supporting display name, timezone, locale, week start day, and private `avatars` Storage upload/removal.
- Idempotent Phase 1 Supabase migration (`supabase/migrations/202612180001_phase1_profiles_and_storage.sql`) with `profiles` table, `handle_new_user()` trigger, owner-only RLS policies, and private `avatars` Storage policies.
- Android (`INTERNET`, `habitflow://auth-callback`) and iOS (`NSPhotoLibraryUsageDescription`, `NSCameraUsageDescription`, `CFBundleURLTypes`) configuration.
- Unit, widget, and `.env.development` Supabase initialization smoke tests.

## [0.1.0-phase0] — 2026-12-18

### Added
- Multi-platform Flutter project scaffold targeting **Android**, **iOS**, and **Windows Desktop** (`com.habitflow`).
- Strict `analysis_options.yaml` lint configuration and `.gitignore` protections for `.env*` files.
- Clean architecture directory structure (`lib/app`, `lib/core`, `lib/data`, `lib/domain`, `lib/features`, `lib/services`, `supabase/`, `test/`).
- Compile-time `AppEnvironment` configuration & security validation rejecting accidental `service_role` / `sb_secret_` keys.
- Typed `AppFailure` error hierarchy (`ValidationFailure`, `LocalDatabaseFailure`, `NetworkFailure`, `AuthenticationFailure`, `PermissionFailure`, `SyncFailure`, `ConflictFailure`, `StorageFailure`, `ConfigurationFailure`).
- Material 3 Light, Dark, and System theme system (`AppTheme`, `HabitFlowColors`, `ThemeModeController`) with pre-bootstrap `SharedPreferences` loading to prevent startup theme flash.
- GoRouter configuration across all 8 main sections and Phase 1 auth/onboarding routes with responsive `AdaptiveAppShell` (desktop collapsible sidebar, tablet rail, mobile bottom bar + drawer).
- Initial project documentation (`README.md`, `PROJECT_STATUS.md`, `CHANGELOG.md`, `supabase/README.md`, `.env.example`).
- Unit and widget tests covering environment validation, theme persistence, responsive shell navigation, and layout size classes.
