# HabitFlow Offline-First & Supabase Synchronization Architecture

## Overview
HabitFlow uses SQLite (`sqflite` / `sqflite_common_ffi` / `sqflite_common_ffi_web`) as the local source of truth paired with a transactional outbox queue (`sync_outbox`), 3-way conflict resolution (`ConflictResolutionService`), and a single-flight synchronization engine (`SyncManager`) to keep habits, completion logs, tasks, profiles, avatars, and user preferences synchronized with Supabase PostgreSQL and Supabase Storage (`avatars`).

## 1. Local Database Schema (SQLite v5)
Managed in `lib/core/database/database_helper.dart` with non-destructive `onUpgrade` migrations (`v1 -> v5`):
- **`habits`, `habit_logs`, `tasks`**: Include `id`, `user_id`, `created_at`/`updated_at`, `deleted_at`, `last_synced_at`, `server_revision`, `is_deleted`, `sync_pending`, and `version`. Partial unique index `idx_logs_unique_occurrence` enforces deduplicated completion logs per `(user_id, habit_id, completed_at)` while `is_deleted = 0`.
- **`user_profiles` & `user_preferences`**: Per-user profile cache (including local offline avatar queue fields `local_avatar_path`, `local_avatar_bytes`, `avatar_upload_status`, `previous_remote_avatar_path`) and settings (including `auto_sync_enabled` and `wifi_only_sync`).
- **`sync_outbox`**: Durable outbox storing `operation_id`, `record_id`, `user_id`, `entity`, `operation_type` (`create` | `update` | `upsert` | `delete`), `payload`, `base_payload`, `base_version`, `created_at`, `updated_at`, `last_attempted_at`, `status` (`pending` | `syncing` | `synced` | `failed` | `conflict` | `auth_required`), `retry_count`, `last_error`, and `next_retry_at`.
- **`sync_cursors` & `sync_conflicts`**: Durable per-user incremental sync watermarks (`cursor_at`, `cursor_revision`) and conflict audit history (`sync_conflicts`).

## 2. Local-First CRUD & Outbox Coalescing
1. Domain datasources (`HabitsLocalDatasource`, `TasksLocalDatasource`, `ProfileLocalDatasource`, `PreferencesLocalDatasource`) write changes to SQLite immediately and enqueue/coalesce the outbox operation inside the **same SQLite transaction** (`db.transaction`).
2. `SyncOutboxRepository.enqueueInTransaction`:
   - `CREATE -> UPDATE` before first upload keeps `operation_type = 'create'`.
   - `CREATE -> DELETE` before first upload cancels the pending outbox item cleanly so transient drafts never pollute the cloud.
   - Repeated `UPDATE`s retain the earliest pre-edit `base_payload` snapshot for 3-way field merging.
3. UI providers (`HabitsProvider`, `TasksProvider`, `ProfileProvider`, `PreferencesProvider`) notify listeners immediately from local SQLite without waiting on network I/O.

## 3. Two-Way Pull-Then-Push Engine (`SyncManager`)
- **Single-flight lock**: Prevents overlapping sync passes (`_isSyncing` + follow-up loop preserving `_syncRequestedManual` and `_syncRequestedForceRetry`).
- **Triggers**: App startup, app lifecycle resume, connectivity restore (`ConnectivityService`), debounced provider mutations (`scheduleSync`), manual `Sync Now` (`syncNow(manual: true)`), periodic timer (`AppConfig.syncInterval`), and Supabase Realtime `postgres_changes` events on `habits`, `habit_logs`, and `tasks`.
- **Network & Session Gates**: Checks connectivity (`ConnectivityService.isSyncPermitted(wifiOnlySync: ...)`). On cellular while `wifi_only_sync = true`, automatic sync pauses with `wifiOnlyPaused = true` without dropping queued edits; manual `Sync Now` overrides Wi-Fi-only gating. Expired sessions pause queued items under `SyncQueueStatus.authRequired` (`Sync pause — sign in required`) until re-authenticated.
- **Dependency Ordering**: Pulls paginated deltas (`cursor_at`) first, resolves conflicts via `ConflictResolutionService`, and pushes due outbox entries strictly parent-first (`user_profiles` -> `user_preferences` -> `habits` -> `tasks` -> `habit_logs`).

## 4. Conflict Resolution & Retry Policy
- **ConflictResolutionService**:
  - Local tombstones (`is_deleted = 1`) take precedence over concurrent edits to prevent deleted items from reappearing.
  - Non-conflicting edits across fields are automatically merged via **3-way field merge** using `base_payload`, bumped `version`, and replaced outbox payload (`three_way_merged`).
  - Same-field collisions fall back deterministically using `server_revision` and server-controlled `updated_at`.
- **RetryHandler**: Classifies connectivity/timeouts, rate limits / `5xx` transient errors (exponential backoff with jitter), auth expiration, and permanent RLS (`42501`) / schema validation errors (marked `failed` for manual recovery without infinite retry loops).

## 5. Entity Mapping (Local SQLite <-> Supabase PostgreSQL)

| Local SQLite Table | Supabase Table | Primary Key | Ownership Column | Sync Direction & Rules |
|---|---|---|---|---|
| `habits` | `public.habits` | `id` (TEXT UUID) | `user_id` | Bidirectional pull-then-push; soft-delete tombstone (`is_deleted = 1`, `deleted_at`); 3-way field merge via `base_payload` + `server_revision` |
| `habit_logs` | `public.habit_logs` | `id` (TEXT UUID) | `user_id` (+ `habit_id` FK) | Bidirectional pull-then-push strictly after parent `habits`; partial unique index prevents duplicate completion occurrences |
| `tasks` | `public.tasks` | `id` (TEXT UUID) | `user_id` | Bidirectional pull-then-push; soft-delete tombstone + 3-way field merge |
| `user_profiles` | `public.profiles` | `user_id` (UUID) | `user_id` | Bidirectional upsert by `user_id`; local avatar bytes stored offline and uploaded asynchronously to private `avatars/<user_id>/...` Storage path |
| `user_preferences` | `public.user_preferences` | `user_id` (UUID) | `user_id` | Bidirectional upsert by `user_id`; device fallback cache in `SharedPreferences` for theme pre-auth |
| `sync_outbox` | *(Local only)* | `operation_id` | `user_id` | Durable transactional queue; survives restarts & refreshes; coalesces `create/update/delete` per record |
| `sync_cursors` | *(Local only)* | `user_id` | `user_id` | Durable incremental pull checkpoint (`cursor_at`, `cursor_revision`) |
| `sync_conflicts` | *(Local only)* | `id` | `user_id` | Local conflict resolution audit trail |

## 6. Flutter Web & Browser Storage Architecture & Limitations
- **Web SQLite Engine**: Uses `sqflite_common_ffi_web` backed by `web/sqflite_sw.js` (SharedWorker) and `web/sqlite3.wasm`, persisting SQLite blocks into browser IndexedDB (`sqflite_databases`).
- **Write Durability**: Local datasource transactions invoke `DatabaseHelper.flushPersistence()` after commit so `IndexedDbFileSystem` flushes buffered WASM writes to IndexedDB before confirming local save status, preventing data loss on immediate browser refreshes (`F5`).
- **Fixed Origin Port**: IndexedDB storage is strictly partitioned per browser origin (`scheme://host:port`). Always run local web builds on a fixed port (`--web-port=8080`, configured in `.vscode/launch.json`).
- **Browser Storage Limitations**:
  - Private / InPrivate Edge windows clear IndexedDB when the session closes.
  - Clearing site data / browser cache or severe OS disk pressure eviction deletes browser-stored IndexedDB. Use **Settings -> Cloud Backup, Storage & Restore -> Export Full Backup (JSON)** or Cloud Sync for durable cross-session recovery.

## 7. Required Supabase Setup
1. Execute `supabase_data_persistence_fix.sql` (or sequential migrations in `supabase/migrations/` through `005_sync_metadata_revisions.sql`) in **Supabase Dashboard -> SQL Editor**.
2. Deploy `supabase/functions/delete-account/index.ts` via `supabase functions deploy delete-account`.
