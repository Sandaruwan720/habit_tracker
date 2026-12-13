import 'package:sqflite/sqflite.dart';
import '../../../../core/database/database_helper.dart';
import '../../../../core/sync/conflict_resolution_service.dart';
import '../../../../core/sync/sync_outbox_item.dart';
import '../../../../core/sync/sync_outbox_repository.dart';
import '../models/user_preferences_model.dart';

class PreferencesLocalDatasource {
  PreferencesLocalDatasource({
    SyncOutboxRepository? outbox,
    ConflictResolutionService? conflictService,
  })  : _outbox = outbox ?? SyncOutboxRepository(),
        _conflictService = conflictService ?? ConflictResolutionService();

  final SyncOutboxRepository _outbox;
  final ConflictResolutionService _conflictService;

  Future<Database> get _db => DatabaseHelper.database;

  Future<UserPreferencesModel?> getPreferences(String userId) async {
    final db = await _db;
    final rows = await db.query(
      'user_preferences',
      where: 'user_id = ? AND is_deleted = 0',
      whereArgs: [userId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return UserPreferencesModel.fromDbMap(rows.single);
  }

  Future<UserPreferencesModel> upsertPreferences(
    UserPreferencesModel prefs, {
    bool enqueueOutbox = true,
  }) async {
    final db = await _db;
    final map = prefs.toDbMap();
    await db.transaction((txn) async {
      final existingRows = await txn.query(
        'user_preferences',
        where: 'user_id = ?',
        whereArgs: [prefs.userId],
        limit: 1,
      );
      await txn.insert(
        'user_preferences',
        map,
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      if (enqueueOutbox) {
        await _outbox.enqueueInTransaction(
          txn,
          userId: prefs.userId,
          entity: 'user_preferences',
          recordId: prefs.userId,
          operationType: existingRows.isEmpty
              ? SyncOperationType.create
              : SyncOperationType.update,
          payload: map,
          basePayload: existingRows.isEmpty ? null : existingRows.first,
          baseVersion: prefs.version,
        );
      }
    });
    await DatabaseHelper.flushPersistence();
    if (enqueueOutbox) DatabaseHelper.recordLocalSaveTimestamp();
    return prefs;
  }

  Future<void> markPreferencesSynced(UserPreferencesModel snapshot) async {
    await DatabaseHelper.markSnapshotSynced(
      'user_preferences',
      snapshot.toDbMap(),
      (row) => UserPreferencesModel.fromDbMap(row).toDbMap(),
    );
  }

  Future<ConflictResolutionOutcome> mergeRemotePreferences(
    UserPreferencesModel remote,
  ) async {
    final map = remote.toDbMap()..['sync_pending'] = 0;
    return _conflictService.mergeRemoteRecord(
      table: 'user_preferences',
      remoteRow: map,
    );
  }
}
