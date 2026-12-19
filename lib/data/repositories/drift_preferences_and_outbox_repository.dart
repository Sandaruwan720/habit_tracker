import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/database/daos/account_dao.dart';
import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/user_preferences_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/repositories/local_repositories.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:uuid/uuid.dart';

class DriftPreferencesRepository implements PreferencesLocalRepository {
  DriftPreferencesRepository(this._db, {Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  @override
  Stream<UserPreferencesEntity?> watchPreferences(String userId) {
    return _db.accountDao
        .watchPreferences(userId)
        .map((row) => row == null ? null : DriftMappers.toPreferences(row));
  }

  @override
  Future<UserPreferencesEntity> getOrCreatePreferences(String userId) async {
    return _db.runSafe(() async {
      final existing = await _db.accountDao.getPreferences(userId);
      if (existing != null) {
        return DriftMappers.toPreferences(existing);
      }
      final now = DateTime.now().toUtc();
      final created = UserPreferencesEntity(
        id: _uuid.v4(),
        userId: userId,
        createdAt: now,
        updatedAt: now,
      );
      await _db.transaction(() async {
        await _db.accountDao.upsertPreferences(_toCompanion(created));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'user_preferences',
          entityId: created.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(created.toPayloadJson()),
          createdAt: now,
        );
      });
      return created;
    }, fallbackMessage: 'Unable to load local user preferences.');
  }

  @override
  Future<UserPreferencesEntity> savePreferences(
    UserPreferencesEntity preferences,
  ) async {
    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing = await _db.accountDao.getPreferences(
          preferences.userId,
        );
        final opType = existing == null
            ? OutboxOperationType.insert
            : OutboxOperationType.update;
        final updated = preferences.copyWith(
          version: existing == null ? 1 : existing.version + 1,
          updatedAt: now,
        );
        await _db.accountDao.upsertPreferences(_toCompanion(updated));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: updated.userId,
          entityType: 'user_preferences',
          entityId: updated.id,
          operationType: opType.value,
          payloadJson: jsonEncode(updated.toPayloadJson()),
          baseServerVersion: existing?.version,
          baseUpdatedAt: existing?.updatedAt,
          createdAt: now,
        );
        return updated;
      });
    }, fallbackMessage: 'Unable to save user preferences locally.');
  }

  static UserPreferencesTableCompanion _toCompanion(UserPreferencesEntity p) {
    return UserPreferencesTableCompanion(
      id: Value(p.id),
      userId: Value(p.userId),
      theme: Value(p.theme),
      dateFormat: Value(p.dateFormat),
      timeFormat: Value(p.timeFormat),
      notificationsEnabled: Value(p.notificationsEnabled),
      quietHoursJson: Value(p.quietHoursJson),
      dailyReviewTime: Value(p.dailyReviewTime),
      gamificationEnabled: Value(p.gamificationEnabled),
      version: Value(p.version),
      createdAt: Value(p.createdAt.toUtc()),
      updatedAt: Value(p.updatedAt.toUtc()),
      syncedAt: Value(p.syncedAt?.toUtc()),
    );
  }
}

class DriftOutboxRepository implements OutboxLocalRepository {
  DriftOutboxRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<OutboxSummary> watchOutboxSummary(String userId) {
    return _db.outboxDao.watchSummary(userId);
  }

  @override
  Stream<SyncMetadataData?> watchSyncMetadata(String userId) {
    return _db.outboxDao.watchSyncMetadata(userId);
  }

  @override
  Stream<List<ConflictRecord>> watchUnresolvedConflicts(String userId) {
    return _db.outboxDao.watchUnresolvedConflicts(userId);
  }

  @override
  Stream<List<OutboxOperation>> watchRecentOperations(
    String userId, {
    int limit = 30,
  }) {
    return _db.outboxDao.watchRecentForUser(userId, limit: limit);
  }

  @override
  Future<int> getPendingCount(String userId) {
    return _db.runSafe(
      () => _db.outboxDao.countUnresolved(userId),
      fallbackMessage: 'Unable to inspect local sync outbox.',
    );
  }

  @override
  Future<AccountStorageCounts> getStorageCounts(String userId) {
    return _db.runSafe(
      () => _db.accountDao.getAccountStorageCounts(userId),
      fallbackMessage: 'Unable to calculate local storage statistics.',
    );
  }

  @override
  Future<void> clearAccountLocalData(
    String userId, {
    bool allowWithPendingOutbox = false,
  }) {
    return _db.runSafe(
      () => _db.accountDao.clearAccountLocalData(
        userId,
        allowWithPendingOutbox: allowWithPendingOutbox,
      ),
      fallbackMessage: 'Unable to clear account local data.',
    );
  }
}

/// Drift-backed storage adapter for `local_profiles` synced with Phase 1
/// Supabase profiles without breaking synchronous UI expectations.
class DriftLocalProfileStore {
  DriftLocalProfileStore(this._db);

  final AppDatabase _db;

  Future<UserProfile?> read(String userId) async {
    return _db.runSafe(() async {
      final row = await _db.accountDao.getLocalProfile(userId);
      return row == null ? null : DriftMappers.toUserProfile(row);
    }, fallbackMessage: 'Unable to read local profile.');
  }

  Future<void> write(UserProfile profile, {DateTime? syncedAt}) async {
    await _db.runSafe(() async {
      await _db.accountDao.upsertLocalProfile(
        LocalProfilesCompanion(
          id: Value(profile.id),
          displayName: Value(profile.displayName),
          avatarPath: Value(profile.avatarPath),
          timezone: Value(profile.timezone),
          locale: Value(profile.locale),
          weekStartsOn: Value(profile.weekStartsOn),
          createdAt: Value(profile.createdAt.toUtc()),
          updatedAt: Value(profile.updatedAt.toUtc()),
          syncedAt: Value((syncedAt ?? DateTime.now()).toUtc()),
        ),
      );
    }, fallbackMessage: 'Unable to persist local profile.');
  }
}
