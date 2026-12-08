/// Pure domain entity for a one-time actionable task.
class TaskEntity {
  const TaskEntity({
    required this.id,
    required this.userId,
    required this.title,
    this.description,
    this.priority = 2, // 1 = Low, 2 = Medium, 3 = High
    this.dueOn,
    this.completedAt,
    this.status = 'pending', // 'pending' | 'completed'
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.lastSyncedAt,
    this.serverRevision = 0,
    this.isDeleted = false,
    this.version = 1,
  });

  final String id;
  final String userId;
  final String title;
  final String? description;
  final int priority;
  final DateTime? dueOn;
  final DateTime? completedAt;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final DateTime? lastSyncedAt;
  final int serverRevision;
  final bool isDeleted;
  final int version;

  bool get isCompleted => status == 'completed';

  bool isOverdue([DateTime? reference]) {
    if (isCompleted || dueOn == null) return false;
    final now = reference ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueOn!.year, dueOn!.month, dueOn!.day);
    return due.isBefore(today);
  }

  bool isDueToday([DateTime? reference]) {
    if (dueOn == null) return false;
    final now = reference ?? DateTime.now();
    return dueOn!.year == now.year &&
        dueOn!.month == now.month &&
        dueOn!.day == now.day;
  }

  bool isUpcoming([DateTime? reference]) {
    if (isCompleted || dueOn == null) return false;
    final now = reference ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueOn!.year, dueOn!.month, dueOn!.day);
    return due.isAfter(today);
  }

  TaskEntity copyWith({
    String? id,
    String? userId,
    String? title,
    String? description,
    bool clearDescription = false,
    int? priority,
    DateTime? dueOn,
    bool clearDueOn = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isDeleted,
    int? version,
  }) {
    return TaskEntity(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description:
          clearDescription ? null : (description ?? this.description),
      priority: priority ?? this.priority,
      dueOn: clearDueOn ? null : (dueOn ?? this.dueOn),
      completedAt:
          clearCompletedAt ? null : (completedAt ?? this.completedAt),
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      version: version ?? this.version,
    );
  }
}
