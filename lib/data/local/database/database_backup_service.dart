import 'dart:io';

import 'package:path/path.dart' as p;

/// Creates pre-migration snapshots of the SQLite file before risky schema
/// upgrades (§10.3) without ever deleting the active database.
abstract final class DatabaseBackupService {
  static const int maxRetainedBackups = 3;

  static Future<File?> createPreUpgradeBackup({
    required File databaseFile,
    required int fromVersion,
    required int toVersion,
  }) async {
    if (!await databaseFile.exists()) {
      return null;
    }

    final backupDir = Directory(p.join(databaseFile.parent.path, 'backups'));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }

    final stamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    final backupPath = p.join(
      backupDir.path,
      '${p.basenameWithoutExtension(databaseFile.path)}_v${fromVersion}_to_v${toVersion}_$stamp.sqlite.bak',
    );
    final copied = await databaseFile.copy(backupPath);
    await _pruneOldBackups(backupDir);
    return copied;
  }

  static Future<void> _pruneOldBackups(Directory backupDir) async {
    final files = await backupDir
        .list()
        .where((e) => e is File && e.path.endsWith('.sqlite.bak'))
        .cast<File>()
        .toList();
    if (files.length <= maxRetainedBackups) {
      return;
    }
    files.sort(
      (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
    );
    for (final obsolete in files.skip(maxRetainedBackups)) {
      try {
        await obsolete.delete();
      } catch (_) {
        // Best-effort cleanup of old migration backups.
      }
    }
  }
}
