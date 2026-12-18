# HabitFlow — Complete Flutter Project Specification

## Premium Offline-First Habit Tracking Application

**Document type:** Product Requirements Document (PRD) + Software Requirements Specification (SRS) + Technical Architecture + Database Design + Implementation Roadmap  
**Version:** 2.0 — Flutter Edition  
**Status:** Development blueprint  
**Product name:** HabitFlow (working name; may be renamed before release)  
**Primary platforms:** Android, iOS, Windows Desktop  
**Framework:** Flutter  
**Primary programming language:** Dart  
**Backend:** Supabase (PostgreSQL, Authentication, Storage, optional Realtime)  
**Local database:** SQLite through Drift  
**Architecture:** Offline-first, local-first, automatic two-way cloud synchronization  
**Design direction:** Premium SaaS-inspired productivity experience, with Light and Dark themes

---

# 1. Executive Summary

Build a premium, cross-platform Habit Tracker application that helps users create positive routines, reduce unwanted behaviours, track daily progress, understand long-term consistency, and improve through meaningful feedback.

The application must support Android, iOS, and Windows from one Flutter/Dart codebase. Core features must remain usable without an internet connection. User changes must be written to the local SQLite database first. When connectivity returns, a synchronization engine must safely upload pending changes to Supabase and download changes made on the user's other devices.

The product should combine useful ideas from established habit and productivity applications while maintaining its own identity, interaction design, and visual language. It must not copy another product's branding, proprietary artwork, or exact screen layouts.

## 1.1 Product principles

1. **Local-first:** Persist user actions locally before showing a successful save state.
2. **Offline-capable:** Core habit management, check-ins, history, and local analytics remain available offline.
3. **Cloud-backed:** Supabase provides authentication, remote backup, and cross-device synchronization.
4. **No silent data loss:** Failed operations remain queued, visible, retryable, and recoverable.
5. **Private by default:** All private records are protected by Supabase Row Level Security (RLS).
6. **Fast and calm UX:** Quick check-ins, clear progress, low-friction habit creation, and accessible design.
7. **Progress over perfection:** Missed days should be represented honestly without shaming users.
8. **One codebase, multiple platforms:** Shared business logic and UI where appropriate, with platform-specific integrations isolated behind services.

## 1.2 Platform expectations

| Platform | Delivery | Important considerations |
|---|---|---|
| Android | Native Flutter application | Local notifications, background scheduling, app lifecycle |
| iOS | Native Flutter application | Notification permissions, background execution restrictions, App Store signing |
| Windows | Flutter desktop application | SQLite storage, desktop layouts, Windows notification support where configured |

The core app must not depend on a permanent internet connection. Cloud authentication and initial restore on a new device do require connectivity.

---

# 2. Product Research and Design Analysis

The following products are reference points for product thinking. The intention is to learn from their publicly described patterns, not to clone their UI or proprietary assets. Features may differ by platform and subscription tier; verify current behaviour before treating any reference feature as a mandatory requirement.

## 2.1 Habitify — clean habit planning and progress

Reference: https://habitify.me/

Useful ideas:
- A clean daily habit planner rather than a crowded task list.
- Habit routines and personal goals.
- Progress feedback and statistics.
- Calendar-aware planning.
- Clear separation between today's actions and long-term goals.

HabitFlow decision: use a focused Today dashboard with a compact completion summary, grouped habits, clear progress indicators, and a separate analytics area.

## 2.2 Habitica — optional gamification and accountability

References:
- https://habitica.com/
- https://habitica.com/static/features

Useful ideas:
- Distinguish flexible habits, scheduled recurring tasks, and one-off to-dos.
- Optional rewards and experience points.
- Positive and negative habit behaviours represented differently.

HabitFlow decision: provide optional lightweight rewards. Do not force game mechanics on users who prefer a calm productivity tool. Social challenges are outside the first release.

## 2.3 TickTick — productivity workflow and reminders

Reference: https://ticktick.com/features

Useful ideas:
- Calendar views and flexible organization.
- Tags, filters, and recurring schedules.
- Multiple reminder options.
- Habit statistics and optional focus concepts.

HabitFlow decision: use a flexible schedule builder, useful filters, calendar history, and an optional focus timer later. Keep the core product centred on habits rather than becoming a full project-management suite.

## 2.4 Streaks — simple check-ins and habit flexibility

Reference: https://streaks.app/

Useful ideas:
- Quick completion interactions.
- Current and best streaks.
- Positive and “break a habit” tracking.
- Timed habits and daily notes.
- Flexible schedules.

HabitFlow decision: a habit should be completable with one clear action when appropriate. Support scheduled rest days and frequency targets.

## 2.5 Productive — routines and guided habit experience

Reference: https://productiveapp.io/

Useful ideas:
- Morning, Afternoon, and Evening routine groups.
- Habit templates and suggested categories.
- Clear reminders and routine scheduling.
- Polished visual hierarchy.

HabitFlow decision: offer reusable routine templates and a guided first-run setup.

## 2.6 Way of Life — visual history and reflection

Reference: https://wayoflifeapp.com/

Useful ideas:
- Historical completion patterns.
- Clear positive, negative, and neutral states.
- Optional notes alongside check-ins.
- Understandable trend views.

HabitFlow decision: provide a month grid, habit-level history, and optional daily notes. Do not rely on colour alone to communicate completion.

## 2.7 Loop Habit Tracker — flexible schedules and offline privacy

References:
- https://loophabits.org/
- https://play.google.com/store/apps/details?id=org.isoron.uhabits

Useful ideas:
- Flexible schedules: selected days, every few days, and weekly frequency goals.
- Per-habit reminders.
- Long-term history and statistics.
- Offline operation and data export.

HabitFlow decision: the schedule engine must support more than “every day.” Offline use and user-controlled export are core qualities.

## 2.8 HabitKit — heatmap and multiple tracking types

Reference: https://habitkit.app/

Useful ideas:
- Yes/No, count, and measure-based habits.
- Quit habits with a daily limit.
- Daily, selected weekday, weekly, monthly, and interval schedules.
- Notes, categories, reminders, dashboard views, and export.

HabitFlow decision: support multiple measurement types and a yearly heatmap. Make export and backup discoverable.

## 2.9 Research synthesis

| Area | Inspiration | HabitFlow decision |
|---|---|---|
| Daily dashboard | Habitify, TickTick | Focused Today view and progress summary |
| Flexible schedules | Streaks, Loop, HabitKit | Daily, selected weekdays, interval, weekly/monthly targets |
| Quick completion | Streaks | One-action check-in with undo |
| Analytics | Habitify, TickTick, Way of Life | Weekly/monthly/yearly reports |
| Heatmap | HabitKit, Loop | Yearly activity heatmap |
| Notes | Streaks, Way of Life | Optional check-in notes |
| Routines | Productive | Morning/Afternoon/Evening and custom groups |
| Gamification | Habitica | Optional points and badges; off by default |
| Offline | Loop | Local database and offline-first workflows |
| Backup/export | Loop, HabitKit | CSV/JSON export and cloud restore |
| Reminders | TickTick, Streaks, Loop | Per-habit reminders and daily review reminders |

---

# 3. Goals, Non-Goals, and Success Criteria

## 3.1 Goals

- Create, edit, archive, restore, and delete habits.
- Track habits using completion, count, duration, or measurable values.
- Support flexible schedules and targets.
- Display daily, weekly, monthly, and yearly progress.
- Provide analytics, streaks, heatmaps, and reports.
- Work offline after the app has been initialized and the user has previously authenticated on that device.
- Save core changes to SQLite before cloud synchronization.
- Synchronize local and cloud changes automatically and safely.
- Support multiple devices for the same account.
- Provide secure authentication and user-specific data access.
- Offer responsive Android, iOS, and Windows layouts.
- Support local notifications where the platform permits.

## 3.2 Non-goals for the first release

- Full social network, public profiles, chat, or friend feeds.
- Complex team administration.
- Medical advice, diagnosis, or health-device interpretation.
- Full project-management functionality.
- Guaranteed background synchronization at an exact time when the operating system has suspended or terminated the app.
- Offline sign-in on a brand-new device with no previous local session.
- Guaranteed notification delivery if the user denies permissions or the operating system blocks delivery.

## 3.3 Success criteria

- A habit check-in is committed to SQLite before the UI confirms it.
- Core app features remain usable in airplane mode.
- Every pending cloud operation is represented in a durable local outbox.
- Reconnection triggers synchronization without duplicate records.
- Changes from another signed-in device eventually appear locally.
- Users cannot read or modify another user's private data.
- No core data is lost after app restart, temporary network loss, or sync retry.
- The UI clearly distinguishes “Saved locally”, “Sync pending”, “Synced”, and “Sync failed”.
- Dark and light themes are complete across all screens.
- Critical flows pass automated and manual tests on Android, iOS, and Windows.

---

# 4. Target Users and Main Use Cases

## 4.1 Target users

- Students tracking study, reading, exercise, and sleep routines.
- Professionals building consistent daily routines.
- Fitness-focused users tracking workouts, hydration, and movement.
- Users trying to reduce unwanted behaviours.
- Users who need offline access or move between devices.

## 4.2 Main user journeys

1. Install app → register → verify email → sign in → onboarding.
2. Create a habit from scratch or from a template.
3. Check in from the Today dashboard.
4. Edit a check-in or undo an accidental completion.
5. Review weekly and monthly reports.
6. View yearly heatmap and best streak.
7. Lose internet → continue using the app → see “Saved on this device”.
8. Regain internet → queued changes synchronize with Supabase.
9. Sign in on another device → restore cloud data and synchronize.
10. Export personal data or request account deletion.

---

# 5. Programming Languages and Technology Stack

This section replaces the previous web stack. **Do not use Next.js, React, TypeScript, Dexie.js, or IndexedDB for the Flutter application.**

## 5.1 Programming languages

| Language | Use |
|---|---|
| **Dart** | Main application language for Flutter UI, business logic, repositories, sync engine, and platform services |
| **SQL** | Supabase PostgreSQL schema, indexes, constraints, RLS policies, functions, and migrations |
| **Kotlin** | Optional Android-specific native integration only when a Flutter plugin cannot provide a required feature |
| **Swift** | Optional iOS-specific native integration only when a Flutter plugin cannot provide a required feature |
| **C++ / C# / Win32 APIs** | Not part of normal application development; only relevant for rare Windows-native integration work |

Dart is the primary language. SQL is required for the cloud database. Kotlin and Swift are optional platform integration languages, not languages required for everyday feature development.

## 5.2 Recommended technology stack

| Layer | Technology | Responsibility |
|---|---|---|
| Cross-platform framework | Flutter | Android, iOS, Windows application |
| Main language | Dart | UI, domain logic, repositories, services |
| UI foundation | Material 3 + custom Flutter widgets | Premium responsive interface |
| State management | Riverpod (`flutter_riverpod`) | App state, dependency injection, async state |
| Navigation | GoRouter | Routing, nested navigation, auth redirects |
| Remote backend | Supabase | Authentication, PostgreSQL, Storage, optional Realtime |
| Supabase SDK | `supabase_flutter` | Flutter integration with Supabase |
| Local database | SQLite | Durable local structured storage |
| SQLite abstraction | Drift (`drift`, `drift_flutter`) | Typed queries, transactions, migrations, streams |
| Connectivity | `connectivity_plus` | Network state hints; not proof that internet is reachable |
| Background scheduling | `workmanager` where supported | Best-effort background sync triggers |
| Notifications | `flutter_local_notifications` | Local reminders |
| Charts | `fl_chart` | Habit analytics and progress charts |
| Date/time | `intl`, `timezone` | Date formatting, locale, timezone-aware reminders |
| Models | Dart records/classes; optionally Freezed | Immutable domain and data models |
| JSON | `json_serializable` / `freezed` if selected | Model serialization |
| IDs | `uuid` | Client-generated stable identifiers |
| Secure storage | `flutter_secure_storage` only for app secrets that need it | Secure platform storage; do not duplicate Supabase session handling without a reason |
| Preferences | `shared_preferences` | Small non-critical preferences only |
| Images | `image_picker` | Profile avatar selection |
| File export | `file_picker`, `share_plus`, platform file APIs | Export and share user data |
| Testing | `flutter_test`, `mocktail` | Unit and widget tests |
| Integration testing | `integration_test` | End-to-end platform flows |
| Static analysis | `flutter analyze` | Dart/Flutter diagnostics |
| Formatting | `dart format` | Consistent source formatting |
| Backend migrations | Supabase CLI + SQL | Versioned database schema and policies |
| Version control | Git + GitHub | Source history and collaboration |

Package versions must be checked for compatibility with the selected stable Flutter SDK when implementation begins. Pin dependencies in `pubspec.lock`.

## 5.3 Recommended core packages

Example package list (verify current versions before adding):

```yaml
dependencies:
  flutter:
    sdk: flutter

  flutter_riverpod: ^2.6.1
  go_router: ^14.8.1
  supabase_flutter: ^2.8.4

  drift: ^2.25.1
  drift_flutter: ^0.2.4
  sqlite3_flutter_libs: ^0.5.29

  connectivity_plus: ^6.1.3
  workmanager: ^0.6.0
  flutter_local_notifications: ^18.0.1

  fl_chart: ^0.70.2
  intl: ^0.19.0
  timezone: ^0.10.0
  uuid: ^4.5.1

  shared_preferences: ^2.5.2
  flutter_secure_storage: ^9.2.4
  image_picker: ^1.1.2
  file_picker: ^8.3.7
  share_plus: ^10.1.4

dev_dependencies:
  flutter_test:
    sdk: flutter
  integration_test:
    sdk: flutter
  drift_dev: ^2.25.2
  build_runner: ^2.4.15
  json_serializable: ^6.9.4
  mocktail: ^1.0.4
  flutter_lints: ^5.0.0
```

This is a starting dependency proposal, not a guarantee that these exact versions will remain the newest or mutually compatible. Confirm package support for Windows, Android, and iOS before implementation. If a package does not support one target, isolate it behind an interface and provide a platform-specific implementation or a documented fallback.

## 5.4 Architecture decision

- Use **Drift + SQLite** as the primary local database.
- Use **Supabase PostgreSQL** as the cloud database.
- Use **Riverpod** for state management and dependency injection.
- Use repositories to separate UI from persistence.
- Use a durable outbox and sync engine for reliable two-way synchronization.
- Do not use SharedPreferences as the main storage for habits or logs.
- Do not write normal feature mutations directly from widgets to Supabase.

Official references:
- Flutter: https://docs.flutter.dev/
- Dart: https://dart.dev/
- Riverpod: https://riverpod.dev/
- GoRouter: https://pub.dev/packages/go_router
- Supabase Flutter: https://supabase.com/docs/reference/dart/introduction
- Drift: https://drift.simonbinder.eu/
- SQLite: https://www.sqlite.org/docs.html
- Workmanager: https://pub.dev/packages/workmanager
- Connectivity Plus: https://pub.dev/packages/connectivity_plus
- Flutter Local Notifications: https://pub.dev/packages/flutter_local_notifications
- fl_chart: https://pub.dev/packages/fl_chart

---

# 6. Application Architecture

## 6.1 High-level architecture

```text
┌─────────────────────────────────────────────────────────────┐
│                    Flutter Application                      │
│                                                             │
│  Screens / Widgets                                          │
│        │                                                    │
│  Riverpod Providers                                         │
│        │                                                    │
│  Feature Controllers / Use Cases                            │
│        │                                                    │
│  Repository Interfaces                                      │
│        │                                                    │
│  ┌─────────────────────┐       ┌─────────────────────────┐  │
│  │ Local Repository    │       │ Remote Repository       │  │
│  │ Drift / SQLite      │       │ Supabase Client         │  │
│  └──────────┬──────────┘       └────────────┬────────────┘  │
│             │                               │               │
│  ┌──────────▼──────────┐       ┌────────────▼────────────┐  │
│  │ Local Database      │       │ Sync Engine             │  │
│  │ Tables + Queries    │◄─────►│ Outbox / Push / Pull    │  │
│  └─────────────────────┘       └────────────┬────────────┘  │
└────────────────────────────────────────────┼────────────────┘
                                             │ HTTPS
                                  ┌──────────▼──────────────┐
                                  │ Supabase                │
                                  │ Auth + PostgreSQL       │
                                  │ Storage + Realtime      │
                                  └─────────────────────────┘
```

## 6.2 Layer responsibilities

**Presentation layer**
- Flutter screens and reusable widgets.
- Theme, responsive layouts, forms, dialogs, and accessibility.
- Reads state through Riverpod providers.
- Does not contain SQL or direct Supabase calls.

**Application layer**
- Use cases and feature controllers.
- Coordinates repositories and domain services.
- Validates actions and exposes loading/error/success states.

**Domain layer**
- Habit, schedule, check-in, goal, routine, and analytics rules.
- Platform-independent calculations.
- No Flutter widget dependencies and no direct database/network dependency.

**Data layer**
- Drift database, DAOs, local repositories.
- Supabase data sources and remote repositories.
- DTO mapping and serialization.
- Sync queue, push/pull, conflict handling.

**Platform services**
- Notifications, connectivity, background scheduling, file export, avatar selection.
- Wrap plugins behind interfaces so core business logic remains testable.

---

# 7. Application Information Architecture

## 7.1 Main navigation

1. **Overview** — dashboard and daily summary.
2. **My Habits** — all habits, categories, filters, and management.
3. **Routines** — grouped routines and templates.
4. **Calendar** — daily, weekly, and monthly history.
5. **Analytics** — trends, consistency, streaks, and comparisons.
6. **Goals** — longer-term goals and milestones.
7. **Achievements** — optional rewards and milestones.
8. **Settings** — profile, appearance, reminders, data, privacy, and sync.

## 7.2 Platform-specific navigation

**Android and iOS**
- Use a compact bottom navigation for primary destinations.
- Use a navigation drawer or “More” destination for secondary sections.
- Use touch-friendly controls and appropriate safe-area handling.
- Support phone and tablet layouts.

**Windows**
- Use a collapsible left navigation rail/sidebar.
- Use a top app bar with page title, quick add, sync status, and profile menu.
- Use keyboard shortcuts only where they improve usability.
- Support window resizing and minimum usable dimensions.
- Use hover and focus states without making hover essential.

The same feature set and data model must be used across all platforms. Layouts may adapt to platform size and interaction style.

---

# 8. UI/UX Design System

## 8.1 Visual direction

Use a **Premium SaaS Dashboard** visual language adapted for native Flutter applications.

The interface should feel:
- Professional, calm, modern, and premium.
- Clean rather than crowded.
- Consistent across Android, iOS, and Windows.
- Data-rich without overwhelming the user.
- Friendly and motivating without childish game styling.

Suggested visual foundation:
- Neutral slate/stone surfaces.
- One documented primary brand accent.
- Semantic colours for success, warning, danger, and information.
- Rounded cards with restrained shadows and subtle borders.
- Clear typographic scale and generous spacing.
- Consistent icon sizes and stroke weights.
- Avoid excessive gradients, glass effects, animations, and decorative charts.

## 8.2 Theme requirements

- Dark theme.
- Light theme.
- System theme.
- Theme choice saved locally immediately.
- Theme preference synchronized to the user's cloud profile.
- Avoid a flash of the wrong theme on app startup.
- All charts, dialogs, tooltips, calendars, menus, and empty/error states must support both themes.
- Respect reduced-motion settings where practical.

## 8.3 Responsive design

**Phone**
- One primary content column.
- Bottom navigation.
- Compact cards and clear touch targets.
- Habit check-in actions reachable with one hand where practical.

**Tablet**
- Wider cards and optional two-column layouts.
- Navigation rail or drawer.
- Calendar and analytics can use more horizontal space.

**Windows desktop**
- Sidebar plus main content.
- Optional right-side detail panel.
- Wider analytics layouts and keyboard-friendly interactions.
- No stretched full-width text or oversized cards.

## 8.4 Accessibility

- Target WCAG 2.2 AA principles where applicable to native UI.
- Support screen readers and semantic labels.
- Provide visible focus states for keyboard navigation.
- Do not communicate status by colour alone.
- Ensure adequate contrast and readable text scaling.
- Support system font scaling without clipping.
- Respect reduced motion.
- Charts must have a text summary or accessible data representation.

---

# 9. Functional Requirements

## 9.1 Authentication and onboarding

- Email/password registration and login.
- Email verification.
- Password reset.
- Sign out.
- Optional OAuth providers may be added later.
- Supabase session persistence through the official Flutter SDK.
- Profile with display name, avatar, locale, timezone, and preferences.
- Onboarding asks a small number of optional questions and suggests starter habits.
- A previously authenticated user can continue core local workflows when offline, subject to local session and device security state.
- A new device requires online authentication before private cloud data can be restored.
- If a session expires while offline, keep already downloaded local data available according to the documented privacy policy; require re-authentication before cloud sync or sensitive account actions.

## 9.2 Habit creation and management

Each habit should support:
- Name and optional description.
- Icon and colour.
- Category.
- Habit type.
- Schedule.
- Target and unit where applicable.
- Reminder settings.
- Start date and optional end date.
- Routine/group.
- Notes.
- Active, archived, or deleted state.

Habit types:

1. **Boolean:** Done / Not done.
2. **Count:** e.g. 8 glasses of water, 20 pages.
3. **Duration:** e.g. 30 minutes of exercise.
4. **Measurement:** numeric amount with a user-defined unit.
5. **Limit / quit habit:** track a value that should remain at or below a configured daily limit.
6. **Positive/negative behaviour:** optional direction for trends and rewards.

The habit type determines the check-in input and progress calculation. Do not force every habit into a checkbox.

## 9.3 Schedule engine

Support:
- Every day.
- Selected weekdays.
- Every N days.
- N times per week.
- N times per month.
- Every N weeks.
- Custom interval rules where practical.
- Start and end dates.
- Target per period.
- Scheduled rest days.

Store schedule rules in a structured, validated model. The UI must show which days a habit is due. A missed day that was not scheduled must not count as a failure.

## 9.4 Check-ins and logs

- One-tap completion for Boolean habits.
- Numeric entry for count/measurement habits.
- Duration entry or timer for duration habits.
- Optional note.
- Edit or undo a check-in.
- Prevent accidental duplicate check-ins where only one is allowed per period.
- Support multiple check-ins per day for configured habits.
- Store event timestamps in UTC and calculate the habit's local calendar date using the user's configured timezone.
- Keep an audit-friendly event history.
- All check-ins must be written to SQLite first.

## 9.5 Dashboard

Show:
- Greeting and current local date.
- Today's completion percentage.
- Completed / due / remaining habits.
- Current streak summary.
- Today's habit list grouped by routine or category.
- Quick check-in controls.
- Weekly progress preview.
- Small consistency chart.
- Motivational insight based on actual user data.
- Sync status and last successful sync time.
- Quick-add habit action.

Dashboard states:
- No habits yet.
- All habits completed.
- No habits due today.
- Offline mode.
- Sync error.
- First-time loading.
- Large habit lists.

## 9.6 Calendar and history

- Month calendar with completion summaries.
- Week view.
- Day detail panel.
- Habit-specific history.
- Filter by category and habit.
- Show scheduled, completed, skipped, and missed states distinctly.
- Allow editing eligible historical check-ins.
- Do not treat future dates as missed.

## 9.7 Analytics and reports

Provide:
- Daily completion rate.
- Weekly completion rate.
- Monthly completion rate.
- Yearly consistency.
- Current streak.
- Best streak.
- Total completions.
- Habit-level success rate.
- Average count/duration/value.
- Trend comparison between selected periods.
- Most consistent habits.
- Habits needing attention.
- Yearly heatmap.
- Category breakdown.
- Downloadable CSV report.

Calculation rules:
- Denominator includes only scheduled opportunities in the selected period.
- Archived habits should not distort active-habit completion rates.
- Do not count future scheduled opportunities as failures.
- Explain how percentages are calculated.
- Handle timezone and daylight-saving transitions safely.
- A streak is based on the habit's schedule, not blindly on consecutive calendar days.

## 9.8 Goals and milestones

- Create a goal with title, description, target, unit, start date, and due date.
- Link one or more habits to a goal.
- Track goal progress.
- Milestone notifications.
- Goal status: not started, active, completed, paused, archived.
- Store goals locally and sync them.

## 9.9 Routines and templates

- Create Morning, Afternoon, Evening, or custom routines.
- Assign habits to routines.
- Reorder routines and habits.
- Starter templates: Study, Fitness, Reading, Hydration, Mindfulness, and Sleep.
- Preview habits before applying a template.
- Template changes must not overwrite existing user habits.

## 9.10 Reminders and notifications

- Per-habit reminder times.
- Daily review reminder.
- Optional reminder snooze.
- Avoid repeated notifications after a habit is completed.
- Respect timezone and quiet hours.
- Ask permission contextually.
- Store reminder preferences locally and sync them.
- Use `flutter_local_notifications` for local notifications.
- Android notification channels and runtime permission requirements must be configured.
- iOS notification authorization must be requested appropriately.
- Windows notification support must be verified against the selected plugin version and app packaging.
- Do not promise exact delivery when the operating system delays or blocks background work.

## 9.11 Optional gamification

- Points for completed scheduled habits.
- Levels or milestones.
- Badges for meaningful achievements.
- Custom rewards.
- User can disable gamification.
- Never remove points or shame users for missed habits.
- Avoid making rewards the only way to measure progress.

## 9.12 Profile and settings

- Edit display name.
- Upload/change/remove avatar.
- Manage timezone, locale, week start day, and date format.
- Dark/light/system theme.
- Reminder preferences.
- Data export.
- Cloud restore / resync.
- Sync status and pending changes.
- Account security and sign-out.
- Account deletion workflow with clear confirmation.

---

# 10. Offline-First Local Database Architecture

## 10.1 Non-negotiable rule

**SQLite through Drift is the immediate operational data layer. Supabase is the cloud synchronization and backup layer.**

For every core create/update/delete/check-in action:

1. Validate input.
2. Start a local SQLite transaction.
3. Write or update the local entity.
4. Insert a corresponding outbox operation in the same transaction.
5. Commit the transaction.
6. Update the UI from local database streams/providers.
7. If online and authenticated, request synchronization.
8. If offline or sync fails, keep local data and the pending operation.
9. Show a truthful status such as “Saved on this device — waiting to sync”.

Never wait for Supabase before saving a user's habit completion.

## 10.2 Local database technology

Use:
- SQLite as the local relational database.
- Drift for typed tables, DAOs, queries, streams, transactions, and schema migrations.
- Client-generated UUIDs so the same ID can be used locally and in Supabase.

Suggested local tables:
- `local_profiles`
- `user_preferences`
- `categories`
- `routines`
- `habits`
- `habit_logs`
- `goals`
- `goal_habits`
- `reminders`
- `achievements`
- `outbox_operations`
- `sync_metadata`
- `conflict_records`

All user-owned local records must include `user_id` after authentication. The local database must support multiple accounts safely or explicitly isolate/clear account-scoped caches after a confirmed account switch. Never expose one user's local records to another signed-in user.

## 10.3 Local schema migrations

- Use Drift schema versioning.
- Write explicit migration steps.
- Preserve existing user data during upgrades.
- Test upgrades from every supported released schema version.
- Never delete the local database as a shortcut to fix a migration.
- Include a backup/recovery strategy for risky migrations.
- Keep local migration code and cloud SQL migrations separate.

## 10.4 Outbox queue

Each local mutation that must reach the cloud creates a durable outbox item in the same SQLite transaction.

Suggested fields:
- `operation_id` — UUID idempotency identifier.
- `entity_type`.
- `entity_id`.
- `operation_type` — INSERT, UPDATE, DELETE.
- `user_id`.
- `payload_json`.
- `base_server_version` or `base_updated_at`.
- `created_at`.
- `attempt_count`.
- `next_retry_at`.
- `status` — pending, processing, failed, conflict.
- `last_error`.

Queue requirements:
- Persist queue items in SQLite.
- Process in deterministic order where dependencies require it.
- Batch operations when safe.
- Retry transient errors with exponential backoff and jitter.
- Do not retry permanent validation or authorization errors forever.
- Never discard an item until server success or a deliberate resolution is recorded.
- Use `operation_id` for idempotency/deduplication.
- Prevent concurrent sync workers from processing the same operation using a database lock/lease.
- Resume pending work on app startup, app resume, connectivity change, and scheduled background opportunities.
- Treat connectivity events as hints; verify actual server reachability with a request.

## 10.5 Synchronization flow

### Push local changes

1. Confirm actual network reachability and valid authenticated session.
2. Acquire a sync lock for the current user.
3. Select pending outbox items for that user.
4. Send operations to Supabase using safe upsert/RPC patterns.
5. Server verifies ownership and validates the operation.
6. Server records the idempotency key or otherwise makes the operation safe to repeat.
7. On confirmed success, update local `synced_at` / server version and mark the queue item complete.
8. On timeout, keep the item pending because the server may have committed it.
9. Retry safely using the same operation ID.

### Pull remote changes

1. Store a per-user sync cursor.
2. Fetch records updated after the last confirmed cursor, in pages.
3. Include soft-deleted/tombstone records.
4. Apply changes to SQLite transactionally.
5. Preserve local pending edits; do not overwrite unsynced local data.
6. Advance the cursor only after the page has been successfully applied.
7. Continue until all pages are processed.

### Two-way sync

- Push and pull must both run.
- Supabase Realtime may trigger a pull but must not be the only durable synchronization mechanism.
- A foreground reconnect sync must exist even if Realtime is enabled.
- A full reconciliation sync must be possible from Settings.

## 10.6 Conflict resolution

Conflicts occur when the same record is edited on multiple devices while offline.

Required behaviour:
- Use `updated_at` and/or a monotonically increasing `version`.
- Keep the local pending version until resolution is complete.
- Merge non-overlapping fields where safe.
- For the same field changed on two devices, use a documented deterministic policy.
- Recommended default: server-side version check and explicit conflict record; do not silently discard user data.
- For habit logs, prefer immutable event IDs and idempotent inserts. Corrections should be explicit updates or compensating events.
- Show conflict UI only when automatic safe merge is not possible.
- Record the resolution outcome and preserve enough metadata for debugging.

Do not rely on “last write wins” alone for all entities.

## 10.7 Deletion and tombstones

- Use soft deletes with `deleted_at`.
- Sync tombstones to every device.
- Do not physically remove cloud rows immediately if another device may still need the deletion.
- Retain tombstones for a documented period.
- Restore should create a new valid update rather than erasing deletion history.
- Exclude deleted records from normal UI queries.

## 10.8 Connectivity and background execution limitations

- `connectivity_plus` reports network connection type; it does not guarantee the internet or Supabase is reachable.
- Trigger a sync attempt after app startup, app resume, and connectivity changes.
- Use Workmanager for best-effort background opportunities on supported platforms.
- Android background work is subject to OS scheduling, battery optimization, and network constraints.
- iOS background execution is heavily controlled by the operating system; exact timing is not guaranteed.
- Windows background scheduling differs from mobile and should not be assumed to behave like Android WorkManager.
- Always sync on next app launch/resume if background work did not run.
- Do not promise synchronization while an app is force-stopped or the device is powered off.

## 10.9 Offline authentication and privacy

- Use Supabase Flutter SDK session handling; do not invent a second password/session system.
- Never store a user's password in SQLite or SharedPreferences.
- Keep account-scoped local data associated with the correct `user_id`.
- Require an online session for first-time sign-in and cloud restore on a new device.
- Define what happens to cached data after logout. Provide a clear privacy-safe policy.
- Do not clear pending local changes on logout without warning and an explicit recovery policy.
- Avoid logging tokens, passwords, private habit notes, or sensitive payloads.

---

# 11. Supabase Backend Design

## 11.1 Supabase services

Use:
- Supabase Auth for identity and sessions.
- Supabase PostgreSQL for structured application data.
- Supabase Storage for profile avatars.
- Supabase Realtime optionally for change notifications.
- SQL migrations checked into source control.

## 11.2 Suggested database tables

All user-owned tables should include:
- `id uuid primary key`
- `user_id uuid not null references auth.users(id)`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`
- `deleted_at timestamptz null` where soft delete is needed
- `version bigint not null default 1` where optimistic concurrency is used

### `profiles`
- `id` UUID primary key referencing `auth.users(id)`
- `display_name`
- `avatar_path`
- `timezone`
- `locale`
- `week_starts_on`
- `created_at`
- `updated_at`

### `user_preferences`
- `id`
- `user_id`
- `theme`
- `date_format`
- `time_format`
- `notifications_enabled`
- `quiet_hours`
- `daily_review_time`
- `created_at`
- `updated_at`

### `categories`
- `id`
- `user_id`
- `name`
- `icon`
- `color`
- `sort_order`
- `created_at`
- `updated_at`
- `deleted_at`

### `routines`
- `id`
- `user_id`
- `name`
- `description`
- `time_of_day`
- `sort_order`
- `created_at`
- `updated_at`
- `deleted_at`

### `habits`
- `id`
- `user_id`
- `category_id`
- `routine_id`
- `name`
- `description`
- `icon`
- `color`
- `habit_type`
- `schedule_json`
- `target_value`
- `unit`
- `daily_limit`
- `allow_multiple_logs`
- `start_date`
- `end_date`
- `reminder_config`
- `is_active`
- `created_at`
- `updated_at`
- `deleted_at`
- `version`

### `habit_logs`
- `id`
- `user_id`
- `habit_id`
- `local_date` (date in user's configured timezone)
- `value_numeric`
- `duration_seconds`
- `is_completed`
- `note`
- `occurred_at`
- `created_at`
- `updated_at`
- `deleted_at`
- `version`
- `operation_id` (unique idempotency key where appropriate)

### `goals`
- `id`
- `user_id`
- `title`
- `description`
- `target_value`
- `unit`
- `start_date`
- `due_date`
- `status`
- `created_at`
- `updated_at`
- `deleted_at`
- `version`

### `goal_habits`
- `id`
- `user_id`
- `goal_id`
- `habit_id`
- `created_at`
- `updated_at`
- `deleted_at`

### `reminders`
- `id`
- `user_id`
- `habit_id`
- `reminder_time`
- `timezone`
- `days_of_week`
- `enabled`
- `created_at`
- `updated_at`
- `deleted_at`

### `achievements`
- `id`
- `user_id`
- `achievement_key`
- `earned_at`
- `metadata`
- Unique constraint on (`user_id`, `achievement_key`).

### `sync_operations` (recommended idempotency ledger)
- `id`
- `user_id`
- `operation_id`
- `entity_type`
- `entity_id`
- `result`
- `created_at`
- Unique constraint on (`user_id`, `operation_id`).

Use JSONB for structured schedule/reminder configuration only when validated by application and server rules. Keep frequently queried fields as typed columns.

## 11.3 Row Level Security

Enable RLS on every table exposed to the client.

For user-owned tables:
- SELECT: `auth.uid() = user_id`
- INSERT: `auth.uid() = user_id`
- UPDATE: `auth.uid() = user_id` in both `USING` and `WITH CHECK`
- DELETE: restrict to the owner; prefer soft delete for syncable records.

For `profiles`, ensure `id = auth.uid()`.

Security requirements:
- Never disable RLS to “fix” sync errors.
- Never put Supabase `service_role` or secret keys in the app.
- Use only the project's publishable/anon client key in the Flutter app.
- Treat the client key as public; RLS is the real data access boundary.
- Validate ownership on every server-side/RPC mutation.
- Add foreign keys and indexes.
- Test RLS using at least two separate user accounts.
- Ensure avatar Storage policies restrict paths to the authenticated user.
- Keep migrations and policies in source control.

## 11.4 Indexes and constraints

Add indexes for:
- `(user_id, updated_at)`
- `(user_id, local_date)`
- `(user_id, habit_id, local_date)`
- `(user_id, deleted_at)`
- Foreign key columns.
- Unique operation idempotency keys.
- Unique daily log constraints only where habit settings require one log per date.

## 11.5 Migrations and schema validation

- Keep SQL migrations under `supabase/migrations/`.
- Apply migrations to a development project before production.
- Generate and commit typed Supabase database definitions if used.
- After changing tables, verify grants, RLS, foreign keys, and API schema visibility.
- Include migration tests and a documented recovery process.
- Do not assume a table exists because it appears in Dart models.

---

# 12. Environment Configuration and Secrets

Use environment configuration for public client values and keep secrets out of source control.

Example `.env.example`:

```env
SUPABASE_URL=
SUPABASE_PUBLISHABLE_KEY=
```

The Flutter application can load configuration through a chosen environment strategy (for example, `--dart-define`, a build configuration package, or a dotenv package). Choose one approach and document it consistently.

Requirements:
- Use the correct Supabase Project URL and publishable key for the environment.
- Do not hardcode real credentials in Dart files.
- Do not commit real `.env` files or local secret files.
- Add local environment files to `.gitignore`.
- Use separate development and production configuration.
- Never include a Supabase service-role/secret key in a mobile or desktop client.
- A compiled Flutter app can be inspected; any value shipped in the client must be treated as public.
- Validate required values at startup and show a safe configuration error.
- Do not print keys or tokens in logs.

Example environment files:
- `.env.example`
- `.env.development`
- `.env.production`

Only public client configuration belongs in the shipped app. Server-only secrets must remain in trusted server infrastructure, such as Supabase Edge Functions or a separate backend.

---

# 13. Recommended Flutter Project Structure

```text
habitflow/
├── android/
├── ios/
├── windows/
├── assets/
│   ├── icons/
│   ├── images/
│   └── fonts/
├── supabase/
│   ├── migrations/
│   ├── seed.sql
│   └── config.toml
├── test/
│   ├── unit/
│   ├── widget/
│   ├── integration/
│   └── helpers/
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart
│   │   ├── bootstrap.dart
│   │   ├── router/
│   │   │   └── app_router.dart
│   │   └── providers/
│   ├── core/
│   │   ├── config/
│   │   ├── constants/
│   │   ├── errors/
│   │   ├── extensions/
│   │   ├── platform/
│   │   ├── theme/
│   │   ├── utils/
│   │   └── widgets/
│   ├── data/
│   │   ├── local/
│   │   │   ├── database/
│   │   │   │   ├── app_database.dart
│   │   │   │   ├── tables/
│   │   │   │   ├── daos/
│   │   │   │   └── migrations/
│   │   │   └── local_data_sources/
│   │   ├── remote/
│   │   │   ├── supabase_client.dart
│   │   │   └── remote_data_sources/
│   │   ├── repositories/
│   │   └── sync/
│   │       ├── sync_manager.dart
│   │       ├── sync_scheduler.dart
│   │       ├── sync_queue.dart
│   │       ├── outbox_processor.dart
│   │       ├── push_sync.dart
│   │       ├── pull_sync.dart
│   │       ├── conflict_resolver.dart
│   │       └── sync_lock.dart
│   ├── domain/
│   │   ├── entities/
│   │   ├── enums/
│   │   ├── repositories/
│   │   ├── services/
│   │   └── use_cases/
│   ├── features/
│   │   ├── authentication/
│   │   │   ├── data/
│   │   │   ├── domain/
│   │   │   └── presentation/
│   │   ├── onboarding/
│   │   ├── dashboard/
│   │   ├── habits/
│   │   ├── routines/
│   │   ├── calendar/
│   │   ├── analytics/
│   │   ├── goals/
│   │   ├── achievements/
│   │   ├── reminders/
│   │   ├── profile/
│   │   └── settings/
│   └── services/
│       ├── connectivity/
│       ├── notifications/
│       ├── background/
│       ├── export/
│       └── image/
├── .env.example
├── .gitignore
├── analysis_options.yaml
├── pubspec.yaml
├── pubspec.lock
├── README.md
└── PROJECT_STATUS.md
```

The exact folder structure may be adjusted, but keep presentation, domain logic, local persistence, remote access, and synchronization clearly separated.

---

# 14. Key Engineering Rules

1. Flutter widgets must not call Supabase directly for ordinary habit mutations.
2. Use feature controllers/use cases and repositories.
3. Every cloud-bound local mutation must create an outbox record atomically with the data change.
4. Use client-generated UUIDs for syncable entities.
5. Never use array indexes as database IDs.
6. Use typed domain models and runtime validation.
7. Keep date-only values separate from UTC timestamps.
8. Use the user's timezone for daily habit calculations.
9. Do not assume `connectivity_plus` means the internet is reachable.
10. Never delete pending outbox operations because a request timed out.
11. Never mark an item as synced until the server confirms the operation.
12. Use RLS on every user-owned cloud table.
13. Never ship a service-role key in the client.
14. Keep platform-specific code behind service interfaces.
15. Do not put business logic in large widget build methods.
16. Avoid global mutable state outside the chosen state-management architecture.
17. Use database transactions for related local changes.
18. Handle loading, empty, error, offline, pending-sync, and conflict states.
19. Add tests with every implementation phase.
20. Do not introduce fake production data or non-functional buttons.

---

# 15. State Management, Routing, and Error Handling

## 15.1 Riverpod

Use Riverpod for:
- Dependency injection.
- Authentication state.
- Current profile and preferences.
- Reactive local database streams.
- Feature controllers and async operations.
- Sync status and pending operation counts.
- Theme and locale state.

Keep providers focused. Avoid one enormous global provider that owns the entire app.

## 15.2 GoRouter

Use GoRouter for:
- Authentication routes.
- Onboarding.
- Main application shell.
- Nested feature routes.
- Deep links where required.
- Redirecting unauthenticated users to login.
- Preventing authenticated users from repeatedly seeing onboarding when it is complete.

Routing must not depend on a network call on every page navigation. Use the locally available session/profile state and handle remote refresh asynchronously.

## 15.3 Error handling

Create typed application errors, for example:
- `ValidationFailure`
- `LocalDatabaseFailure`
- `NetworkFailure`
- `AuthenticationFailure`
- `PermissionFailure`
- `SyncFailure`
- `ConflictFailure`
- `StorageFailure`

User-facing messages must be understandable. Technical details belong in sanitized logs and diagnostics.

---

# 16. Testing Strategy

## 16.1 Unit tests

Test:
- Schedule calculations.
- Due-date calculations.
- Streak calculations.
- Completion percentages.
- Timezone/date-boundary behaviour.
- Habit measurement validation.
- Goal progress.
- Conflict resolution.
- Retry/backoff policy.
- Idempotency handling.
- Data mapping between local and remote models.

## 16.2 Local database tests

Test:
- Create/read/update/archive/delete.
- Drift schema upgrades.
- Atomic write + outbox creation.
- App restart persistence.
- Duplicate operation handling.
- Foreign-key relationships.
- Account isolation.
- Local storage errors.

## 16.3 Sync integration tests

Test:
- Offline create → online push.
- Offline update → online push.
- Offline delete → tombstone push.
- Remote update → local pull.
- Two devices edit the same record.
- Request timeout after server commit.
- Duplicate retry with same operation ID.
- Auth expiry while queue contains pending operations.
- User A cannot access User B's records.
- Large paginated pull.
- Reconnect after a long offline period.
- Logout/account switch with pending local data.
- Conflict resolution and recovery.

## 16.4 Widget and integration tests

Test:
- Registration and login.
- Onboarding.
- Create and complete habit.
- Edit habit schedule.
- Change theme and restart.
- Offline create/update/check-in.
- Reconnect and verify sync.
- Calendar and analytics views.
- Export/import.
- Android phone and tablet layouts.
- iOS layout and permission flow.
- Windows resizing and navigation.
- Keyboard and screen-reader critical flows.

## 16.5 Release acceptance checklist

- [ ] `flutter analyze` passes.
- [ ] `dart format --output=none --set-exit-if-changed .` passes.
- [ ] `flutter test` passes.
- [ ] Integration tests pass on target platforms.
- [ ] Supabase RLS tests pass with multiple users.
- [ ] No service-role key in client source or build artifacts.
- [ ] Offline create/update/delete tests pass.
- [ ] Retry and idempotency tests pass.
- [ ] Conflict tests pass.
- [ ] Local database migration tests pass.
- [ ] Android notification permissions/channels verified.
- [ ] iOS notification permission flow verified.
- [ ] Windows build and database persistence verified.
- [ ] Dark and light themes verified.
- [ ] Export and recovery tested.
- [ ] Privacy and account deletion flows reviewed.

---

# 17. Development Roadmap

Implement the project in controlled phases. Do not generate the entire application in one untested step.

## Phase 0 — Project foundation

- Create Flutter project with Android, iOS, and Windows targets.
- Confirm Flutter SDK and all required desktop/mobile toolchains.
- Add linting, formatting, and test setup.
- Configure Riverpod, GoRouter, and theme foundation.
- Establish folder structure and dependency injection.
- Create Supabase project and migration workflow.
- Add environment configuration without committing real secrets.

**Deliverable:** A running Flutter app on the selected target platforms, with routing, theme switching, and project conventions.

## Phase 1 — Authentication and profile

- Supabase Flutter initialization.
- Registration, email verification, login, logout, password reset.
- Session restoration.
- Profile creation and editing.
- RLS and avatar Storage policies.
- Authentication tests.

**Deliverable:** Secure authenticated experience with account-scoped profile data.

## Phase 2 — Local-first database foundation

- Define Drift schema and versioning.
- Implement local repositories for habits, logs, categories, routines, goals, and preferences.
- Implement atomic local writes and durable outbox.
- Implement reactive database streams/providers.
- Add local account isolation.
- Add storage error handling and migration tests.

**Deliverable:** Core CRUD operations work locally without requiring Supabase network requests.

## Phase 3 — Habit management and Today dashboard

- Habit creation wizard.
- Habit types and input controls.
- Schedule builder.
- Categories and routines.
- Today dashboard.
- Check-ins and history.
- Undo/edit check-in.
- Local calculations and streaks.

**Deliverable:** Fully usable offline habit tracker.

## Phase 4 — Supabase schema and synchronization

- SQL migrations and indexes.
- RLS policies.
- Idempotency ledger or safe server-side mutation strategy.
- Push engine.
- Pull engine.
- Retry/backoff.
- Tombstones.
- Conflict handling.
- Sync status UI.
- Two-user and two-device tests.

**Deliverable:** Reliable offline-first two-way cloud synchronization.

## Phase 5 — Calendar and analytics

- Month/week/day calendar.
- Habit heatmap.
- Weekly/monthly/yearly reports.
- Streak and consistency calculations.
- CSV export.
- Cross-platform chart layout.

**Deliverable:** Complete progress insight experience.

## Phase 6 — Goals, reminders, and achievements

- Goal management.
- Routine templates.
- Local notifications.
- Platform permission handling.
- Optional rewards and badges.
- User controls for gamification.

**Deliverable:** Motivation and planning features.

## Phase 7 — Cross-platform polish and production readiness

- Android release configuration.
- iOS signing and release configuration.
- Windows release build.
- Platform-specific UI refinement.
- Background sync best-effort configuration.
- Performance optimization.
- Accessibility review.
- Security review.
- Backup/export and recovery verification.
- Crash reporting/diagnostics plan.
- Production deployment and release documentation.

**Deliverable:** Production-ready Android, iOS, and Windows application.

---

# 18. Definition of Done

A feature is not complete just because the UI appears to work.

For every data feature:
- It has typed models and validation.
- It saves to SQLite first.
- It updates the UI from local database state.
- It creates a durable outbox operation when cloud sync is required.
- It syncs safely to Supabase.
- It recovers after a failed request.
- It is protected by RLS.
- It has unit/integration tests.
- It has empty, loading, error, and offline states.
- It works in both dark and light themes.
- It adapts to Android, iOS, and Windows layouts.
- It does not expose private data across accounts.

The project is not ready for production until offline persistence, automatic two-way sync, retry, idempotency, conflict handling, account isolation, and platform-specific behaviour have been tested.

---

# 19. Implementation Instructions for an AI Coding Agent (Antigravity)

Use this document as the source of truth when implementing HabitFlow.

## 19.1 Mandatory instructions

1. Build a **Flutter application using Dart**, not a Next.js or React web application.
2. Target Android, iOS, and Windows.
3. Use the technology stack in Section 5 unless a documented compatibility issue requires a change.
4. Use Drift + SQLite for local structured persistence.
5. Use Supabase for authentication and cloud data.
6. Use Riverpod for state management and GoRouter for navigation.
7. Implement the app in phases; do not attempt to generate the entire system in one untested step.
8. Prioritize local persistence and sync correctness before building large UI surfaces.
9. Every core mutation must save locally before network synchronization.
10. Implement a persistent outbox and two-way sync; do not use a simplistic “upload everything when online” approach.
11. Preserve local data during schema upgrades, logout flows, and sync failures.
12. Never disable RLS to solve permission errors.
13. Never expose Supabase service-role keys in Flutter code or build artifacts.
14. Do not use fake data in production features. Demo data must be clearly separated.
15. Do not leave buttons, filters, forms, or navigation items non-functional.
16. Do not claim sync success until Supabase confirms it.
17. Add tests with every phase.
18. Keep `PROJECT_STATUS.md` updated with completed work, known issues, migrations, test results, and next steps.
19. Before changing existing code, inspect the project structure and understand current patterns.
20. Avoid unnecessary rewrites or unrelated logic changes.
21. Do not remove working features to make a new feature easier.
22. Use real database migrations and verify that they apply successfully.
23. At the end of each phase, report changed files, commands run, test results, unresolved issues, and exact next steps.
24. Verify each dependency supports the target platform before relying on it.
25. Document any platform-specific fallback honestly; do not claim identical background execution across Android, iOS, and Windows.

## 19.2 Recommended first implementation task

Start with Phase 0 and Phase 1 only. Do not build analytics or gamification before authentication, local persistence, data models, and sync architecture have been designed and tested.

## 19.3 Antigravity workflow

For each phase:
1. Inspect the repository and current implementation.
2. Read this specification and `PROJECT_STATUS.md`.
3. Propose a small implementation plan.
4. Make focused changes only.
5. Run `dart format`.
6. Run `flutter analyze`.
7. Run relevant tests.
8. Fix regressions before continuing.
9. Update `PROJECT_STATUS.md`.
10. Summarize modified files, validation results, and remaining issues.

Do not rewrite the entire app just to introduce a new package or architecture. Preserve working functionality unless the user explicitly approves a replacement.

---

# 20. Official Technical References

## Flutter and Dart
- Flutter documentation: https://docs.flutter.dev/
- Dart language: https://dart.dev/
- Flutter desktop support: https://docs.flutter.dev/platform-integration/desktop
- Flutter testing: https://docs.flutter.dev/testing

## State management and routing
- Riverpod: https://riverpod.dev/
- GoRouter: https://pub.dev/packages/go_router

## Supabase
- Supabase Flutter: https://supabase.com/docs/reference/dart/introduction
- Supabase Auth: https://supabase.com/docs/guides/auth
- PostgreSQL database: https://supabase.com/docs/guides/database
- Row Level Security: https://supabase.com/docs/guides/database/postgres/row-level-security
- Storage: https://supabase.com/docs/guides/storage
- Realtime: https://supabase.com/docs/guides/realtime

## Local database and platform services
- Drift: https://drift.simonbinder.eu/
- SQLite: https://www.sqlite.org/docs.html
- Connectivity Plus: https://pub.dev/packages/connectivity_plus
- Workmanager: https://pub.dev/packages/workmanager
- Flutter Local Notifications: https://pub.dev/packages/flutter_local_notifications
- Shared Preferences: https://pub.dev/packages/shared_preferences
- Flutter Secure Storage: https://pub.dev/packages/flutter_secure_storage

## UI and charts
- Material 3: https://m3.material.io/
- fl_chart: https://pub.dev/packages/fl_chart
- Intl: https://pub.dev/packages/intl

---

# 21. Final Technology Decision

The approved baseline stack for this project is:

| Category | Selected technology |
|---|---|
| Main programming language | **Dart** |
| Application framework | **Flutter** |
| UI system | **Material 3 + custom Flutter components** |
| State management | **Riverpod** |
| Navigation | **GoRouter** |
| Cloud backend | **Supabase** |
| Cloud database | **PostgreSQL** |
| Local database | **SQLite** |
| Local database toolkit | **Drift** |
| Synchronization | **Custom durable outbox + two-way sync engine** |
| Charts | **fl_chart** |
| Notifications | **flutter_local_notifications** |
| Background scheduling | **Workmanager where supported; best effort only** |
| Database language | **SQL** |
| Version control | **Git + GitHub** |

**Final architecture:** Flutter + Dart + Riverpod + GoRouter + Drift/SQLite + Supabase/PostgreSQL.

This stack is intended to deliver one maintainable application for Android, iOS, and Windows, with offline-first data handling and reliable cloud synchronization.
