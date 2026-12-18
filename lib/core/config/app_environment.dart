import 'package:flutter/foundation.dart';

/// Build flavor for the HabitFlow client application.
enum AppFlavor {
  development('development'),
  production('production');

  const AppFlavor(this.nameValue);

  final String nameValue;

  /// Resolves an [AppFlavor] from an environment string.
  static AppFlavor parse(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'production':
      case 'prod':
        return AppFlavor.production;
      case 'development':
      case 'dev':
      default:
        return AppFlavor.development;
    }
  }
}

/// Result of validating public Supabase client configuration at startup.
@immutable
class EnvironmentValidationResult {
  const EnvironmentValidationResult({
    required this.isConfigured,
    required this.issues,
    required this.hasSecurityViolation,
  });

  final bool isConfigured;
  final List<String> issues;
  final bool hasSecurityViolation;
}

/// Compile-time environment configuration loaded via `--dart-define` or
/// `--dart-define-from-file`.
///
/// Never store database passwords, service-role keys, or server secrets here.
@immutable
class AppEnvironment {
  const AppEnvironment({
    required this.flavor,
    required this.supabaseUrl,
    required this.supabasePublishableKey,
  });

  /// Reads environment variables passed via `--dart-define` /
  /// `--dart-define-from-file`.
  factory AppEnvironment.fromDartDefines() {
    const rawFlavor = String.fromEnvironment(
      'APP_ENV',
      defaultValue: 'development',
    );
    const rawUrl = String.fromEnvironment('SUPABASE_URL');
    const rawKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

    return AppEnvironment(
      flavor: AppFlavor.parse(rawFlavor),
      supabaseUrl: rawUrl.trim(),
      supabasePublishableKey: rawKey.trim(),
    );
  }

  final AppFlavor flavor;
  final String supabaseUrl;
  final String supabasePublishableKey;

  /// Validates the configuration safely without exposing secret values.
  EnvironmentValidationResult validate() {
    final issues = <String>[];
    var hasSecurityViolation = false;

    if (supabaseUrl.isEmpty) {
      issues.add('SUPABASE_URL is not configured.');
    } else {
      final parsed = Uri.tryParse(supabaseUrl);
      final isValidHttp =
          parsed != null &&
          parsed.hasScheme &&
          parsed.host.isNotEmpty &&
          (parsed.scheme == 'https' ||
              (parsed.scheme == 'http' &&
                  (parsed.host == 'localhost' || parsed.host == '127.0.0.1')));
      if (!isValidHttp) {
        issues.add(
          'SUPABASE_URL must be a valid https:// URL (or http://localhost for local dev).',
        );
      }
    }

    if (supabasePublishableKey.isEmpty) {
      issues.add('SUPABASE_PUBLISHABLE_KEY is not configured.');
    } else if (_looksLikeServerSecretKey(supabasePublishableKey)) {
      hasSecurityViolation = true;
      issues.add(
        'A server-side secret/service-role key was detected in SUPABASE_PUBLISHABLE_KEY. '
        'Only the public publishable/anon client key may be used in Flutter.',
      );
    }

    return EnvironmentValidationResult(
      isConfigured: issues.isEmpty,
      issues: List<String>.unmodifiable(issues),
      hasSecurityViolation: hasSecurityViolation,
    );
  }

  /// Safe display summary that never prints keys or full credential strings.
  String get safeHostLabel {
    final uri = Uri.tryParse(supabaseUrl);
    if (uri == null || uri.host.isEmpty) {
      return 'Not configured';
    }
    return '${uri.scheme}://${uri.host}';
  }

  static bool _looksLikeServerSecretKey(String key) {
    final normalized = key.trim().toLowerCase();
    return normalized.startsWith('sb_secret_') ||
        normalized.contains('service_role');
  }
}
