import 'package:habitflow/data/local/database/daos/outbox_dao.dart';
import 'package:uuid/uuid.dart';

/// Account-scoped database lease lock preventing overlapping push/pull sync
/// execution on the same SQLite database (§10.4).
class DatabaseSyncLock {
  DatabaseSyncLock(
    this._outboxDao, {
    String? ownerId,
    this.leaseDuration = const Duration(seconds: 90),
  }) : ownerId = ownerId ?? const Uuid().v4();

  final OutboxDao _outboxDao;
  final String ownerId;
  final Duration leaseDuration;

  Future<bool> acquire(String userId, {DateTime? now}) {
    return _outboxDao.tryAcquireSyncLock(
      userId: userId,
      lockOwner: ownerId,
      leaseDuration: leaseDuration,
      now: now,
    );
  }

  Future<void> renew(String userId, {DateTime? now}) {
    return _outboxDao.renewSyncLock(
      userId: userId,
      lockOwner: ownerId,
      leaseDuration: leaseDuration,
      now: now,
    );
  }

  Future<void> release(String userId, {DateTime? now}) {
    return _outboxDao.releaseSyncLock(
      userId: userId,
      lockOwner: ownerId,
      now: now,
    );
  }
}
