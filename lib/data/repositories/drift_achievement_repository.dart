import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/domain/entities/achievement_entity.dart';
import 'package:habitflow/domain/enums/habit_enums.dart';
import 'package:habitflow/domain/repositories/local_repositories.dart';
import 'package:uuid/uuid.dart';

class DriftAchievementRepository implements AchievementLocalRepository {
  DriftAchievementRepository(this._db, {Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final AppDatabase _db;
  final Uuid _uuid;

  @override
  Stream<List<AchievementEntity>> watchAchievements(String userId) {
    return (_db.select(_db.achievements)
          ..where((t) => t.userId.equals(userId))
          ..orderBy([(t) => OrderingTerm.desc(t.earnedAt)]))
        .watch()
        .map(
          (rows) =>
              rows.map(DriftMappers.toAchievement).toList(growable: false),
        );
  }

  @override
  Future<AchievementEntity?> awardAchievementIfMissing({
    required String userId,
    required String achievementKey,
    Map<String, dynamic> metadata = const {},
  }) async {
    final trimmedKey = achievementKey.trim();
    if (trimmedKey.isEmpty) {
      return null;
    }

    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing =
            await (_db.select(_db.achievements)..where(
                  (t) =>
                      t.userId.equals(userId) &
                      t.achievementKey.equals(trimmedKey),
                ))
                .getSingleOrNull();
        if (existing != null) {
          return null;
        }

        final created = AchievementEntity(
          id: _uuid.v4(),
          userId: userId,
          achievementKey: trimmedKey,
          earnedAt: now,
          metadata: metadata,
        );
        await _db
            .into(_db.achievements)
            .insertOnConflictUpdate(_toCompanion(created));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'achievement',
          entityId: created.id,
          operationType: OutboxOperationType.insert.value,
          payloadJson: jsonEncode(created.toPayloadJson()),
          createdAt: now,
        );
        return created;
      });
    }, fallbackMessage: 'Unable to record milestone badge locally.');
  }

  @override
  Future<AchievementEntity> saveAchievementRecord({
    required String userId,
    required String achievementKey,
    DateTime? earnedAt,
    Map<String, dynamic> metadata = const {},
  }) async {
    final trimmedKey = achievementKey.trim();
    if (trimmedKey.isEmpty) {
      throw const ValidationFailure(
        userMessage: 'Achievement key cannot be empty.',
        debugCode: 'ACHIEVEMENT_EMPTY_KEY',
      );
    }

    final now = DateTime.now().toUtc();
    return _db.runSafe(() async {
      return _db.transaction(() async {
        final existing =
            await (_db.select(_db.achievements)..where(
                  (t) =>
                      t.userId.equals(userId) &
                      t.achievementKey.equals(trimmedKey),
                ))
                .getSingleOrNull();

        final entity = existing == null
            ? AchievementEntity(
                id: _uuid.v4(),
                userId: userId,
                achievementKey: trimmedKey,
                earnedAt: (earnedAt ?? now).toUtc(),
                metadata: metadata,
              )
            : DriftMappers.toAchievement(existing).copyWith(
                earnedAt: earnedAt?.toUtc() ?? existing.earnedAt.toUtc(),
                metadata: metadata,
              );

        await _db
            .into(_db.achievements)
            .insertOnConflictUpdate(_toCompanion(entity));
        await _db.outboxDao.enqueueOperation(
          operationId: _uuid.v4(),
          userId: userId,
          entityType: 'achievement',
          entityId: entity.id,
          operationType: existing == null
              ? OutboxOperationType.insert.value
              : OutboxOperationType.update.value,
          payloadJson: jsonEncode(entity.toPayloadJson()),
          createdAt: now,
        );
        return entity;
      });
    }, fallbackMessage: 'Unable to save reward locally.');
  }

  static AchievementsCompanion _toCompanion(AchievementEntity a) {
    return AchievementsCompanion(
      id: Value(a.id),
      userId: Value(a.userId),
      achievementKey: Value(a.achievementKey),
      earnedAt: Value(a.earnedAt.toUtc()),
      metadataJson: Value(a.metadataJson),
      syncedAt: Value(a.syncedAt?.toUtc()),
    );
  }
}
