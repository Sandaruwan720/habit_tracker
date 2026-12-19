import 'package:flutter/foundation.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/config/app_environment_io_stub.dart'
    if (dart.library.io) 'package:habitflow/core/config/app_environment_io.dart';

/// Loads [AppEnvironment] from compile-time `--dart-define` /
/// `--dart-define-from-file` values first, with a debug-only fallback that
/// reads `.env.development`, `.env.local`, or `.env` in local development workspaces.
abstract final class AppEnvironmentLoader {
  static AppEnvironment load({String? workingDirectoryPath}) {
    final defined = AppEnvironment.fromDartDefines();
    if (defined.validate().isConfigured) {
      return defined;
    }

    // In release/profile builds, require explicit --dart-define-from-file.
    if (!kDebugMode || kIsWeb) {
      return defined;
    }

    final fileEnv = loadWorkspaceDotEnv(
      parseEnvContent,
      workingDirectoryPath: workingDirectoryPath,
    );
    return fileEnv ?? defined;
  }

  /// Parses `KEY=VALUE` lines from a `.env*` file into an [AppEnvironment].
  static AppEnvironment? parseEnvContent(String content) {
    final sanitized = content.replaceFirst('\uFEFF', '');
    final values = <String, String>{};
    for (final rawLine in sanitized.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) {
        continue;
      }
      final separatorIndex = line.indexOf('=');
      if (separatorIndex <= 0) {
        continue;
      }
      final key = line.substring(0, separatorIndex).trim();
      var value = line.substring(separatorIndex + 1).trim();
      if (value.length >= 2 &&
          ((value.startsWith('"') && value.endsWith('"')) ||
              (value.startsWith("'") && value.endsWith("'")))) {
        value = value.substring(1, value.length - 1);
      }
      values[key] = value;
    }

    final url = values['SUPABASE_URL'] ?? '';
    final key = values['SUPABASE_PUBLISHABLE_KEY'] ?? '';
    if (url.isEmpty && key.isEmpty) {
      return null;
    }
    return AppEnvironment(
      flavor: AppFlavor.parse(values['APP_ENV'] ?? 'development'),
      supabaseUrl: url,
      supabasePublishableKey: key,
    );
  }
}
