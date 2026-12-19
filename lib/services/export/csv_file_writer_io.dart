import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Writes [content] to a UTF-8 CSV file inside the user's Downloads
/// directory (or application documents directory fallback) and returns its path.
Future<String> writeCsvFileImpl({
  required String filename,
  required String content,
}) async {
  final baseDir =
      await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  final exportDir = Directory(p.join(baseDir.path, 'HabitFlowExports'));
  if (!exportDir.existsSync()) {
    await exportDir.create(recursive: true);
  }
  final target = File(p.join(exportDir.path, filename));
  await target.writeAsString(content, flush: true);
  return target.path;
}
