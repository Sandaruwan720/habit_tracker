import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/entities/habit_schedule.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// Core Habit domain entity with date-only start/end boundaries separate from
/// UTC timestamps (§14 Rule 7).
@immutable
class HabitEntity {
  const HabitEntity({
    required this.id,
    required this.userId,
    this.categoryId,
    this.routineId,
    required this.name,
    this.description,
    required this.icon,
    required this.color,
    required this.habitType,
    this.behaviorDirection = BehaviorDirection.positive,
    required this.schedule,
    this.targetValue,
    this.unit,
    this.dailyLimit,
    this.allowMultipleLogs = false,
    required this.startDate,
    this.endDate,
    this.reminderConfigJson,
    this.notes,
    this.isActive = true,
    this.sortOrder = 0,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncedAt,
  });

  final String id;
  final String userId;
  final String? categoryId;
  final String? routineId;
  final String name;
  final String? description;
  final String icon;
  final int color;
  final HabitType habitType;
  final BehaviorDirection behaviorDirection;
  final HabitSchedule schedule;
  final double? targetValue;
  final String? unit;
  final double? dailyLimit;
  final bool allowMultipleLogs;

  /// Date-only `YYYY-MM-DD` string in the user's configured timezone.
  final String startDate;

  /// Optional date-only `YYYY-MM-DD` string in the user's configured timezone.
  final String? endDate;
  final String? reminderConfigJson;
  final String? notes;
  final bool isActive;
  final int sortOrder;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? syncedAt;

  bool get isDeleted => deletedAt != null;
  bool get isPendingSync => syncedAt == null || updatedAt.isAfter(syncedAt!);

  HabitEntity copyWith({
    String? categoryId,
    bool clearCategoryId = false,
    String? routineId,
    bool clearRoutineId = false,
    String? name,
    String? description,
    String? icon,
    int? color,
    HabitType? habitType,
    BehaviorDirection? behaviorDirection,
    HabitSchedule? schedule,
    double? targetValue,
    String? unit,
    double? dailyLimit,
    bool? allowMultipleLogs,
    String? startDate,
    String? endDate,
    bool clearEndDate = false,
    String? reminderConfigJson,
    String? notes,
    bool? isActive,
    int? sortOrder,
    int? version,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? syncedAt,
  }) {
    return HabitEntity(
      id: id,
      userId: userId,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      routineId: clearRoutineId ? null : (routineId ?? this.routineId),
      name: name ?? this.name,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      habitType: habitType ?? this.habitType,
      behaviorDirection: behaviorDirection ?? this.behaviorDirection,
      schedule: schedule ?? this.schedule,
      targetValue: targetValue ?? this.targetValue,
      unit: unit ?? this.unit,
      dailyLimit: dailyLimit ?? this.dailyLimit,
      allowMultipleLogs: allowMultipleLogs ?? this.allowMultipleLogs,
      startDate: startDate ?? this.startDate,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      reminderConfigJson: reminderConfigJson ?? this.reminderConfigJson,
      notes: notes ?? this.notes,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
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
    'category_id': categoryId,
    'routine_id': routineId,
    'name': name,
    'description': description,
    'icon': icon,
    'color': color,
    'habit_type': habitType.value,
    'behavior_direction': behaviorDirection.value,
    'schedule_json': schedule.toJson(),
    'target_value': targetValue,
    'unit': unit,
    'daily_limit': dailyLimit,
    'allow_multiple_logs': allowMultipleLogs,
    'start_date': startDate,
    'end_date': endDate,
    'reminder_config': reminderConfigJson,
    'notes': notes,
    'is_active': isActive,
    'sort_order': sortOrder,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
  };
}
