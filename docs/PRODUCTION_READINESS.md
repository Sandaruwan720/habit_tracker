# HabitFlow — Production Readiness, Platform Release & Recovery Guide

This document covers HabitFlow's Phase 7 cross-platform build setup, security guarantees, backup/recovery runbooks, diagnostics & crash-reporting architecture, and release acceptance verification.

---

## 1. Environment & Credential Security Guarantees

- Only **public client configuration** (`SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`) is injected at build time via `--dart-define-from-file=.env.production` (or `.env.development`).
- `AppEnvironment.validate()` blocks accidental inclusion of `service_role` or `sb_secret_*` tokens inside client configuration.
- Server-only administrative operations (permanent account deletion via `auth.admin.deleteUser`) live strictly inside the trusted Supabase Edge Function `supabase/functions/delete-account/index.ts`, which uses Supabase Edge Runtime's server-side `SUPABASE_SERVICE_ROLE_KEY`.

---

## 2. Platform Build & Release Instructions

### Windows Desktop (Verified on Current Host)

```powershell
flutter build windows --release --dart-define-from-file=.env.production
```

- Output executable: `build\windows\x64\runner\Release\habitflow.exe`
- **Local Notifications:** Powered by `flutter_local_notifications_windows 4.1.0` using `WindowsInitializationSettings` (`groupName: 'habitflow_reminders'`) for unpackaged Win32 or MSIX distribution. Single-shot upcoming schedules are queued per open session; for scheduled background toast delivery even when the executable is closed, package with an MSIX identity (`msix` package).
- **Background Sync:** Windows does not use `Workmanager`; HabitFlow runs immediate sync on app startup, lifecycle resume, connectivity change hints, and user manual triggers.

### Android (Release APK / App Bundle)

```bash
flutter build appbundle --release --dart-define-from-file=.env.production
```

1. **Signing:** Configure an upload keystore in `android/key.properties` (excluded from Git) and reference it inside `android/app/build.gradle.kts` `signingConfigs.release` before distributing on Google Play.
2. **Gradle & Manifest Setup (Configured):**
   - `compileSdk = 37`, Java 17 target, `isCoreLibraryDesugaringEnabled = true`, `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")`, `multiDexEnabled = true`.
   - `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `ScheduledNotificationReceiver`, and `ScheduledNotificationBootReceiver` configured in `android/app/src/main/AndroidManifest.xml`.
3. **Background Execution:** Uses `workmanager` periodic tasks (`com.habitflow.habitflow.backgroundSync`, `NetworkType.connected`) as best-effort only; Android Doze/App Standby or OEM battery restrictions may defer execution.

### iOS (macOS + Xcode Host Required)

```bash
flutter build ipa --release --dart-define-from-file=.env.production
```

1. **Capabilities & Signing:** Enable **Push/Local Notifications** and **Background Modes (`Background fetch`, `Background processing`)** in Xcode Signing & Capabilities with your Apple Developer Team profile.
2. **Info.plist & AppDelegate (Configured):**
   - `UIBackgroundModes` (`fetch`, `processing`) and `BGTaskSchedulerPermittedIdentifiers` (`com.habitflow.habitflow.backgroundSync`) declared in `ios/Runner/Info.plist`.
   - `WorkmanagerPlugin.setPluginRegistrantCallback` wired in `ios/Runner/AppDelegate.swift`.
   - `DarwinInitializationSettings` requests permissions only contextually when the user enables reminders or requests notification access, never at cold launch.

---

## 3. Cloud Database & Edge Function Deployment

Run all SQL migrations in **Supabase Dashboard → SQL Editor** (or `supabase db push`) in order:
1. `supabase/migrations/202612180001_phase1_profiles_and_storage.sql`
2. `supabase/migrations/202612190001_phase4_sync_schema_and_rls.sql`
3. `supabase/migrations/202612190002_phase6_achievements_sync_rpc.sql`

Deploy the account deletion Edge Function:
```bash
supabase functions deploy delete-account
```

---

## 4. Crash Reporting & Sanitized Diagnostics Plan

- Global handlers (`FlutterError.onError`, `PlatformDispatcher.instance.onError`, `ErrorWidget.builder`) are installed in `bootstrap()` via `AppDiagnosticsService`.
- All diagnostic messages pass through `AppDiagnosticsService.sanitize()`, automatically stripping emails, Bearer tokens, JWTs, `sb_publishable_*` / `sb_secret_*` keys, query secrets, and full Supabase subdomain URLs before storage or clipboard sharing.
- **Production Opt-in Extension:** To forward sanitized fatal events to an external error tracker (e.g., Sentry or Firebase Crashlytics) post-release, add a privacy-filtered reporter callback inside `AppDiagnosticsService.record()` forwarding only `entry.formattedLine` after `sanitize()`.

---

## 5. Backup, Export & Recovery Runbook

1. **Local SQLite Schema Upgrade Backup (`DatabaseBackupService`):** Before any schema upgrade (`onBeforeUpgrade`), Drift writes a timestamped `.sqlite.bak` file beside the database.
2. **User CSV Exports (`CsvExportService`):** Produces RFC-4180 and formula-injection-neutralized Analytics Summary and Check-in History CSVs offline in `HabitFlowExports`.
3. **Full Account JSON Backup & Local Restore (`JsonBackupService`):**
   - **Export:** Writes `habitflow_backup_<date>.json` (`habitflow_backup_v1`) covering preferences, categories, routines, habits, check-in logs, goals, habit links, reminders, and achievements.
   - **Restore:** Validates schema format, binds every record strictly to the signed-in `userId` inside an atomic SQLite transaction, and enqueues durable outbox entries so restored items synchronize to Supabase on reconnect.
4. **Cloud Re-Sync Recovery:** Sign in on any new device -> Pull Sync restores all cloud entities cleanly using keyset pagination without touching pending local changes.
