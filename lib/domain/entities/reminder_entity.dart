import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Per-habit reminder schedule persisted in Drift SQLite and synced via Supabase (§9.10).
@immutable
class ReminderEntity {
  const ReminderEntity({
    required this.id,
    required this.userId,
    required this.habitId,
    required this.reminderTime,
    required this.timezone,
    this.daysOfWeek = const [],
    this.enabled = true,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncedAt,
  });

  final String id;
  final String userId;
  final String habitId;

  /// 24-hour local time string (`HH:mm`).
  final String reminderTime;
  final String timezone;

  /// Optional ISO weekdays (`1` Mon .. `7` Sun). Empty means follow the habit schedule.
  final List<int> daysOfWeek;
  final bool enabled;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? syncedAt;

  bool get isDeleted => deletedAt != null;

  static List<int> parseDaysOfWeekJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const [];
      }
      return decoded
          .whereType<num>()
          .map((e) => e.toInt())
          .where((d) => d >= DateTime.monday && d <= DateTime.sunday)
          .toSet()
          .toList()
        ..sort();
    } catch (_) {
      return const [];
    }
  }

  String get daysOfWeekJson => jsonEncode(daysOfWeek);

  ReminderEntity copyWith({
    String? reminderTime,
    String? timezone,
    List<int>? daysOfWeek,
    bool? enabled,
    int? version,
    DateTime? updatedAt,
    DateTime? deletedAt,
    DateTime? syncedAt,
  }) {
    return ReminderEntity(
      id: id,
      userId: userId,
      habitId: habitId,
      reminderTime: reminderTime ?? this.reminderTime,
      timezone: timezone ?? this.timezone,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
      enabled: enabled ?? this.enabled,
      version: version ?? this.version,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncedAt: syncedAt ?? this.syncedAt,
    );
  }

  Map<String, dynamic> toPayloadJson() => {
    'id': id,
    'user_id': userId,
    'habit_id': habitId,
    'reminder_time': reminderTime,
    'timezone': timezone,
    'days_of_week': daysOfWeek,
    'enabled': enabled,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
  };
}
