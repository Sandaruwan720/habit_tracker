import '../../domain/entities/task_entity.dart';

/// Data layer model for SQLite and Supabase `tasks` serialization.
class TaskModel {
  const TaskModel({
    required this.id,
    required this.userId,
    required this.title,
    this.description,
    required this.priority,
    this.dueOn,
    this.completedAt,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.lastSyncedAt,
    this.serverRevision = 0,
    required this.isDeleted,
    required this.syncPending,
    this.version = 1,
  });

  final String id;
  final String userId;
  final String title;
  final String? description;
  final int priority;
  final String? dueOn; // YYYY-MM-DD
  final String? completedAt; // ISO-8601
  final String status;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String? lastSyncedAt;
  final int serverRevision;
  final int isDeleted;
  final int syncPending;
  final int version;

  static String? _formatDateOnly(DateTime? dt) {
    if (dt == null) return null;
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  factory TaskModel.fromMap(Map<String, dynamic> map) => TaskModel(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        title: map['title'] as String,
        description: map['description'] as String?,
        priority: (map['priority'] as num?)?.toInt() ?? 2,
        dueOn: map['due_on'] as String?,
        completedAt: map['completed_at'] as String?,
        status: map['status'] as String? ?? 'pending',
        createdAt: map['created_at'] as String,
        updatedAt: map['updated_at'] as String,
        deletedAt: map['deleted_at'] as String?,
        lastSyncedAt: map['last_synced_at'] as String?,
        serverRevision: (map['server_revision'] as num?)?.toInt() ?? 0,
        isDeleted: (map['is_deleted'] as num?)?.toInt() ?? 0,
        syncPending: (map['sync_pending'] as num?)?.toInt() ?? 1,
        version: (map['version'] as num?)?.toInt() ?? 1,
      );

  factory TaskModel.fromSupabase(Map<String, dynamic> map) => TaskModel(
        id: map['id'] as String,
        userId: map['user_id'] as String,
        title: map['title'] as String,
        description: map['description'] as String?,
        priority: (map['priority'] as num?)?.toInt() ?? 2,
        dueOn: map['due_on'] as String?,
        completedAt: map['completed_at'] as String?,
        status: map['status'] as String? ?? 'pending',
        createdAt: map['created_at'] as String,
        updatedAt: map['updated_at'] as String,
        deletedAt: map['deleted_at'] as String?,
        lastSyncedAt: map['last_synced_at'] as String?,
        serverRevision: (map['server_revision'] as num?)?.toInt() ?? 0,
        isDeleted: (map['is_deleted'] as bool? ?? false) ? 1 : 0,
        syncPending: 0,
        version: (map['version'] as num?)?.toInt() ?? 1,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'title': title,
        'description': description,
        'priority': priority,
        'due_on': dueOn,
        'completed_at': completedAt,
        'status': status,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted_at': deletedAt,
        'last_synced_at': lastSyncedAt,
        'server_revision': serverRevision,
        'is_deleted': isDeleted,
        'sync_pending': syncPending,
        'version': version,
      };

  Map<String, dynamic> toSupabaseMap({bool includeVersion = true}) => {
        'id': id,
        'user_id': userId,
        'title': title,
        'description': description,
        'priority': priority,
        'due_on': dueOn,
        'completed_at': completedAt,
        'status': status,
        'created_at': createdAt,
        'updated_at': updatedAt,
        if (deletedAt != null) 'deleted_at': deletedAt,
        'is_deleted': isDeleted == 1,
        if (includeVersion) 'version': version,
      };

  TaskEntity toEntity() => TaskEntity(
        id: id,
        userId: userId,
        title: title,
        description: description,
        priority: priority,
        dueOn: dueOn != null ? DateTime.parse(dueOn!) : null,
        completedAt: completedAt != null ? DateTime.parse(completedAt!) : null,
        status: status,
        createdAt: DateTime.parse(createdAt),
        updatedAt: DateTime.parse(updatedAt),
        deletedAt: deletedAt != null ? DateTime.tryParse(deletedAt!) : null,
        lastSyncedAt:
            lastSyncedAt != null ? DateTime.tryParse(lastSyncedAt!) : null,
        serverRevision: serverRevision,
        isDeleted: isDeleted == 1,
        version: version,
      );

  factory TaskModel.fromEntity(TaskEntity e, {bool syncPending = true}) =>
      TaskModel(
        id: e.id,
        userId: e.userId,
        title: e.title,
        description: e.description,
        priority: e.priority,
        dueOn: _formatDateOnly(e.dueOn),
        completedAt: e.completedAt?.toIso8601String(),
        status: e.status,
        createdAt: e.createdAt.toIso8601String(),
        updatedAt: e.updatedAt.toIso8601String(),
        deletedAt: e.deletedAt?.toIso8601String(),
        lastSyncedAt: e.lastSyncedAt?.toIso8601String(),
        serverRevision: e.serverRevision,
        isDeleted: e.isDeleted ? 1 : 0,
        syncPending: syncPending ? 1 : 0,
        version: e.version,
      );
}
