import 'dart:io';

import 'package:habitflow/data/local/database/database_backup_service.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Creates a `.sqlite.bak` snapshot inside app support storage before schema upgrades.
Future<void> backupDatabaseBeforeUpgrade({
  required String databaseName,
  required int fromVersion,
  required int toVersion,
}) async {
  final dir = await getApplicationSupportDirectory();
  final dbFile = File(p.join(dir.path, '$databaseName.sqlite'));
  await DatabaseBackupService.createPreUpgradeBackup(
    databaseFile: dbFile,
    fromVersion: fromVersion,
    toVersion: toVersion,
  );
}

bool isFileSystemPlatformError(Object error) => error is FileSystemException;
