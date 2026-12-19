/// Fallback stub when `dart:io` is unavailable.
Future<String> writeCsvFileImpl({
  required String filename,
  required String content,
}) {
  throw UnsupportedError(
    'Direct file export is only supported on Android, iOS, and desktop IO platforms.',
  );
}
