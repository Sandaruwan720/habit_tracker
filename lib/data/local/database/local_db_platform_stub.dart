/// Stub local database filesystem helpers for non-`dart:io` platforms.
Future<void> backupDatabaseBeforeUpgrade({
  required String databaseName,
  required int fromVersion,
  required int toVersion,
}) async {}

bool isFileSystemPlatformError(Object error) => false;
