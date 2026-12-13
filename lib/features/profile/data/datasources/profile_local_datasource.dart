import 'package:sqflite/sqflite.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/sync/conflict_resolution_service.dart';
import '../../../../core/sync/sync_outbox_item.dart';
import '../../../../core/sync/sync_outbox_repository.dart';
import '../models/user_profile_model.dart';

class ProfileLocalDatasource {
  ProfileLocalDatasource({
    SyncOutboxRepository? outbox,
    ConflictResolutionService? conflictService,
  })  : _outbox = outbox ?? SyncOutboxRepository(),
        _conflictService = conflictService ?? ConflictResolutionService();

  final SyncOutboxRepository _outbox;
  final ConflictResolutionService _conflictService;

  Future<Database> get _db => DatabaseHelper.database;

  Future<UserProfileModel?> getProfile(String userId) async {
    final db = await _db;
    final rows = await db.query(
      'user_profiles',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return UserProfileModel.fromDbMap(rows.single);
  }

  /// Atomically persists [profile] in SQLite and enqueues an outbox task
  /// unless [enqueueOutbox] is false (e.g. initial local seed from auth metadata).
  Future<UserProfileModel> upsertProfile(
    UserProfileModel profile, {
    bool enqueueOutbox = true,
  }) async {
    final db = await _db;
    final map = profile.toDbMap();
    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'user_profiles',
        where: 'user_id = ?',
        whereArgs: [profile.userId],
        limit: 1,
      );
      await txn.insert(
        'user_profiles',
        map,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (enqueueOutbox) {
        await _outbox.enqueueInTransaction(
          txn,
          userId: profile.userId,
          entity: 'user_profiles',
          recordId: profile.userId,
          operationType: existingRows.isEmpty
              ? SyncOperationType.create
              : SyncOperationType.update,
          payload: map,
          basePayload: existingRows.isEmpty ? null : existingRows.first,
          baseVersion: profile.version,
        );
      }
    });
    await DatabaseHelper.flushPersistence();
    if (enqueueOutbox) DatabaseHelper.recordLocalSaveTimestamp();
    return profile;
  }

  /// Marks profile + avatar upload synced only after remote confirmation.
  Future<void> markProfileSynced(
    String userId, {
    required String? remoteAvatarPath,
    required String avatarUploadStatus,
    DateTime? avatarUpdatedAt,
    required int version,
    required String expectedUpdatedAtIso,
  }) async {
    final db = await _db;
    final rows = await db.query(
      'user_profiles',
      where: 'user_id = ?',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final current = rows.single;
    if ((current['updated_at'] as String?) != expectedUpdatedAtIso) {
      // Newer local edit happened while sync was in flight; keep sync_pending=1.
      return;
    }
    await db.update(
      'user_profiles',
      {
        'avatar_path': remoteAvatarPath,
        'avatar_upload_status': avatarUploadStatus,
        'avatar_updated_at': avatarUpdatedAt?.toUtc().toIso8601String(),
        'previous_remote_avatar_path': null,
        'sync_pending': 0,
        'version': version,
      },
      where: 'user_id = ?',
      whereArgs: [userId],
    );
  }

  Future<ConflictResolutionOutcome> mergeRemoteProfile(
    UserProfileModel remote,
  ) async {
    final existing = await getProfile(remote.userId);
    final mergedRow = remote.toMergeDbMap(
      preservedLocalAvatarPath:
          existing?.avatarPath == remote.avatarPath ? existing?.localAvatarPath : null,
      preservedLocalAvatarBytes: existing?.avatarPath == remote.avatarPath
          ? existing?.localAvatarBytesBase64
          : null,
      preservedEmail: existing?.email,
      preservedAccountCreatedAt: existing?.accountCreatedAt,
    );
    return _conflictService.mergeRemoteRecord(
      table: 'user_profiles',
      remoteRow: mergedRow,
    );
  }
}
