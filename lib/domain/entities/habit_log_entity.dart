import 'package:flutter/foundation.dart';

/// Audit-friendly check-in/measurement log entry (§9.4, §11.2).
@immutable
class HabitLogEntity {
  const HabitLogEntity({
    required this.id,
    required this.userId,
    required this.habitId,
    required this.localDate,
    this.valueNumeric,
    this.durationSeconds,
    this.isCompleted = false,
    this.isSkipped = false,
    this.note,
    required this.occurredAt,
    this.operationId,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncedAt,
  });

  final String id;
  final String userId;
  final String habitId;

  /// Date-only `YYYY-MM-DD` in user's configured timezone.
  final String localDate;
  final double? valueNumeric;
  final int? durationSeconds;
  final bool isCompleted;
  final bool isSkipped;
  final String? note;
  final DateTime occurredAt;
  final String? operationId;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? syncedAt;

  bool get isDeleted => deletedAt != null;

  HabitLogEntity copyWith({
    double? valueNumeric,
    int? durationSeconds,
    bool? isCompleted,
    bool? isSkipped,
    String? note,
    DateTime? occurredAt,
    String? operationId,
    int? version,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? syncedAt,
  }) {
    return HabitLogEntity(
      id: id,
      userId: userId,
      habitId: habitId,
      localDate: localDate,
      valueNumeric: valueNumeric ?? this.valueNumeric,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      isCompleted: isCompleted ?? this.isCompleted,
      isSkipped: isSkipped ?? this.isSkipped,
      note: note ?? this.note,
      occurredAt: occurredAt ?? this.occurredAt,
      operationId: operationId ?? this.operationId,
      version: version ?? this.version,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncedAt: syncedAt ?? this.syncedAt,
    );
  }

  Map<String, dynamic> toPayloadJson() => {
    'id': id,
    'user_id': userId,
    'habit_id': habitId,
    'local_date': localDate,
    'value_numeric': valueNumeric,
    'duration_seconds': durationSeconds,
    'is_completed': isCompleted,
    'is_skipped': isSkipped,
    'note': note,
    'occurred_at': occurredAt.toUtc().toIso8601String(),
    'operation_id': operationId,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
  };
}
