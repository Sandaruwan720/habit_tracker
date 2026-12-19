import 'package:drift/drift.dart';

/// Durable local outbox storing pending cloud mutations created atomically in
/// the same SQLite transaction as entity mutations (§10.4).
@TableIndex(
  name: 'idx_outbox_user_status_created',
  columns: {#userId, #status, #createdAt},
)
@TableIndex(
  name: 'idx_outbox_entity',
  columns: {#userId, #entityType, #entityId},
)
class OutboxOperations extends Table {
  @override
  String get tableName => 'outbox_operations';

  TextColumn get operationId => text()();
  TextColumn get userId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operationType => text()();
  TextColumn get payloadJson => text()();
  IntColumn get baseServerVersion => integer().nullable()();
  DateTimeColumn get baseUpdatedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get attemptCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get processedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {operationId};
}

/// Per-user sync cursor, lease lock, and last sync diagnostics (§10.5).
class SyncMetadata extends Table {
  @override
  String get tableName => 'sync_metadata';

  TextColumn get userId => text()();
  DateTimeColumn get lastPullCursor => dateTime().nullable()();
  DateTimeColumn get lastPushAt => dateTime().nullable()();
  DateTimeColumn get lastSuccessfulSyncAt => dateTime().nullable()();
  TextColumn get syncLockOwner => text().nullable()();
  DateTimeColumn get syncLockExpiresAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {userId};
}

/// Explicit conflict records preserved when automatic safe merge cannot
/// resolve conflicting offline edits across devices (§10.6).
@TableIndex(
  name: 'idx_conflicts_user_status',
  columns: {#userId, #resolutionStatus},
)
class ConflictRecords extends Table {
  @override
  String get tableName => 'conflict_records';

  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get localPayloadJson => text()();
  TextColumn get remotePayloadJson => text()();
  IntColumn get localVersion => integer().nullable()();
  IntColumn get remoteVersion => integer().nullable()();
  TextColumn get resolutionStatus =>
      text().withDefault(const Constant('unresolved'))();
  TextColumn get resolutionDetail => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get resolvedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
