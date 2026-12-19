import 'package:flutter/foundation.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';

/// User goal entity linked to contributing habits (§9.8).
@immutable
class GoalEntity {
  const GoalEntity({
    required this.id,
    required this.userId,
    required this.title,
    this.description,
    required this.targetValue,
    required this.unit,
    required this.startDate,
    this.dueDate,
    this.status = GoalStatus.active,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.syncedAt,
  });

  final String id;
  final String userId;
  final String title;
  final String? description;
  final double targetValue;
  final String unit;
  final String startDate;
  final String? dueDate;
  final GoalStatus status;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? syncedAt;

  GoalEntity copyWith({
    String? title,
    String? description,
    double? targetValue,
    String? unit,
    String? startDate,
    String? dueDate,
    bool clearDueDate = false,
    GoalStatus? status,
    int? version,
    DateTime? updatedAt,
    DateTime? deletedAt,
    DateTime? syncedAt,
  }) {
    return GoalEntity(
      id: id,
      userId: userId,
      title: title ?? this.title,
      description: description ?? this.description,
      targetValue: targetValue ?? this.targetValue,
      unit: unit ?? this.unit,
      startDate: startDate ?? this.startDate,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      status: status ?? this.status,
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
    'title': title,
    'description': description,
    'target_value': targetValue,
    'unit': unit,
    'start_date': startDate,
    'due_date': dueDate,
    'status': status.value,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
  };
}
