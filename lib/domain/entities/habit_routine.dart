import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// User-owned routine group (Morning, Afternoon, Evening, or custom).
@immutable
class HabitRoutine {
  const HabitRoutine({
    required this.id,
    required this.userId,
    required this.name,
    this.description,
    this.timeOfDay = RoutineTimeOfDay.anytime,
    this.sortOrder = 0,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncedAt,
  });

  final String id;
  final String userId;
  final String name;
  final String? description;
  final RoutineTimeOfDay timeOfDay;
  final int sortOrder;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? syncedAt;

  bool get isDeleted => deletedAt != null;

  HabitRoutine copyWith({
    String? name,
    String? description,
    RoutineTimeOfDay? timeOfDay,
    int? sortOrder,
    int? version,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? syncedAt,
  }) {
    return HabitRoutine(
      id: id,
      userId: userId,
      name: name ?? this.name,
      description: description ?? this.description,
      timeOfDay: timeOfDay ?? this.timeOfDay,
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
    'name': name,
    'description': description,
    'time_of_day': timeOfDay.value,
    'sort_order': sortOrder,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
  };
}
