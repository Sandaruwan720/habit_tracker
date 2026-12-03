import 'dart:convert';

enum SyncOperationType {
  upsert('upsert'),
  delete('delete');

  const SyncOperationType(this.value);
  final String value;

  static SyncOperationType fromString(String raw) =>
      raw == 'delete' ? SyncOperationType.delete : SyncOperationType.upsert;
}

enum SyncQueueStatus {
  pending('pending'),
  syncing('syncing'),
  synced('synced'),
  failed('failed'),
  conflict('conflict');

  const SyncQueueStatus(this.value);
  final String value;

  static SyncQueueStatus fromString(String raw) {
    for (final s in values) {
      if (s.value == raw) return s;
    }
    return SyncQueueStatus.pending;
  }
}

/// Durable transactional outbox item persisted in SQLite `sync_outbox`.
class SyncOutboxItem {
  const SyncOutboxItem({
    required this.operationId,
    required this.recordId,
    required this.userId,
    required this.entity,
    required this.operationType,
    required this.payload,
    required this.baseVersion,
    required this.createdAt,
    required this.updatedAt,
    required this.status,
    this.retryCount = 0,
    this.lastError,
    this.nextRetryAt,
  });

  final String operationId;
  final String recordId;
  final String userId;
  final String entity; // 'habits' | 'habit_logs' | 'tasks'
  final SyncOperationType operationType;
  final Map<String, dynamic> payload;
  final int baseVersion;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncQueueStatus status;
  final int retryCount;
  final String? lastError;
  final DateTime? nextRetryAt;

  factory SyncOutboxItem.fromMap(Map<String, dynamic> map) {
    final rawPayload = map['payload'] as String? ?? '{}';
    final decoded = jsonDecode(rawPayload) as Map<String, dynamic>;
    final rawNext = map['next_retry_at'] as String?;
    return SyncOutboxItem(
      operationId: map['operation_id'] as String,
      recordId: map['record_id'] as String,
      userId: map['user_id'] as String,
      entity: map['entity'] as String,
      operationType:
          SyncOperationType.fromString(map['operation_type'] as String),
      payload: decoded,
      baseVersion: (map['base_version'] as num?)?.toInt() ?? 1,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      status: SyncQueueStatus.fromString(map['status'] as String? ?? 'pending'),
      retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
      lastError: map['last_error'] as String?,
      nextRetryAt: rawNext != null ? DateTime.parse(rawNext) : null,
    );
  }

  Map<String, Object?> toMap() => {
        'operation_id': operationId,
        'record_id': recordId,
        'user_id': userId,
        'entity': entity,
        'operation_type': operationType.value,
        'payload': jsonEncode(payload),
        'base_version': baseVersion,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'status': status.value,
        'retry_count': retryCount,
        'last_error': lastError,
        'next_retry_at': nextRetryAt?.toUtc().toIso8601String(),
      };
}

/// Summary counts of queued operations for the active user.
class SyncQueueCounts {
  const SyncQueueCounts({
    this.pending = 0,
    this.syncing = 0,
    this.failed = 0,
    this.conflict = 0,
  });

  final int pending;
  final int syncing;
  final int failed;
  final int conflict;

  int get totalUnsynced => pending + syncing + failed;
}
