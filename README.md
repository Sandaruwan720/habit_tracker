# HabitFlow

An offline-first, cross-platform habit tracking application built with **Flutter**, **Dart**, **Riverpod**, **GoRouter**, **Drift (SQLite)**, and **Supabase (PostgreSQL)** targeting **Android**, **iOS**, and **Windows Desktop**.

See [`HabitFlow_Flutter_Full_Project_Specification_v2.md`](HabitFlow_Flutter_Full_Project_Specification_v2.md) for the complete architecture, database design, and roadmap.

## Technology Stack

- **Framework / Language:** Flutter 3.50.1 / Dart 3.14.0
- **State Management:** Riverpod (`flutter_riverpod`)
- **Navigation:** GoRouter (`go_router`)
- **Local Persistence (Phase 2):** Drift + SQLite with durable outbox
- **Cloud Backend (Phase 1 / 4):** Supabase Auth, PostgreSQL (RLS), Storage
- **Calendar, Analytics & Export (Phase 5):** `fl_chart` trend/category visualizations, 52-week heatmap, RFC-4180 CSV export (`share_plus`)
- **Goals, Reminders & Rewards (Phase 6):** Target-linked goals & milestones, 6 starter routine templates, `flutter_local_notifications` with quiet hours & daily review, optional positive-only achievements
- **Production Readiness (Phase 7):** `AppDiagnosticsService` secret-redacted error reporting, full JSON backup & atomic restore (`file_selector`), best-effort `workmanager` background sync (Android/iOS), server-side `delete-account` Edge Function, and [`docs/PRODUCTION_READINESS.md`](docs/PRODUCTION_READINESS.md)
- **Target Platforms:** Android, iOS, Windows Desktop

## Environment Configuration

HabitFlow uses compile-time environment defines via `--dart-define-from-file` so real configuration values stay out of Dart source code and Git history:

1. Copy `.env.example` to `.env.development`:
   ```powershell
   Copy-Item .env.example .env.development
   ```
2. Fill in your public Supabase values in `.env.development`:
   - `SUPABASE_URL`
   - `SUPABASE_PUBLISHABLE_KEY`
3. Run the app:
   ```powershell
   flutter run -d windows --dart-define-from-file=.env.development
   ```

If `.env.development` is not set up yet during Phase 0, you can run directly without it to inspect the Phase 0 foundation shell:

```powershell
flutter run -d windows
```

> **Security note:** Never place `service_role` keys, `sb_secret_*` keys, or database passwords in `.env.development`, `.env.production`, or Flutter source files.

## Verification Commands

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter test test/integration/supabase_init_smoke_test.dart --dart-define-from-file=.env.development
flutter build windows --debug --dart-define-from-file=.env.development
```
