# Changelog

All notable changes to **HabitFlow** will be documented in this file.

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
