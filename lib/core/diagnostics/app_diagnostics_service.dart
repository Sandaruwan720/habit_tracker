import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/constants/app_spacing.dart';
import 'package:material_ui/material_ui.dart';

enum DiagnosticSeverity { info, warning, error }

@immutable
class DiagnosticLogEntry {
  const DiagnosticLogEntry({
    required this.timestampUtc,
    required this.severity,
    required this.category,
    required this.message,
  });

  final DateTime timestampUtc;
  final DiagnosticSeverity severity;
  final String category;
  final String message;

  String get formattedLine =>
      '[${timestampUtc.toIso8601String()}] [${severity.name.toUpperCase()}] [$category] $message';
}

/// Bounded in-memory sanitized diagnostics logger and crash boundary helper
/// (§12, §15.3, §17). Automatically strips emails, JWTs, bearer headers,
/// publishable/secret keys, and Supabase project hosts before storing logs.
class AppDiagnosticsService {
  AppDiagnosticsService({this.maxEntries = 100});

  static final AppDiagnosticsService instance = AppDiagnosticsService();

  final int maxEntries;
  final ListQueue<DiagnosticLogEntry> _entries =
      ListQueue<DiagnosticLogEntry>();
  bool _handlersInstalled = false;

  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-_\.=]+',
    caseSensitive: false,
  );
  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+\.[A-Za-z0-9\-_]+',
  );
  static final RegExp _supabaseKeyPattern = RegExp(
    r'(sb_(publishable|secret)_[A-Za-z0-9_\-]+|service_role[^\s,;"]*)',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _querySecretPattern = RegExp(
    r'([?&](?:apikey|token|access_token|refresh_token|code)=)[^&\s]+',
    caseSensitive: false,
  );
  static final RegExp _supabaseUrlPattern = RegExp(
    r'https://[a-z0-9\-]+\.supabase\.co[^\s]*',
    caseSensitive: false,
  );

  /// Redacts credentials, tokens, emails, and full Supabase endpoints.
  static String sanitize(String raw) {
    return raw
        .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
        .replaceAll(_jwtPattern, '[JWT_REDACTED]')
        .replaceAll(_supabaseKeyPattern, '[KEY_REDACTED]')
        .replaceAll(_emailPattern, '[EMAIL_REDACTED]')
        .replaceAllMapped(_querySecretPattern, (m) => '${m.group(1)}[REDACTED]')
        .replaceAll(_supabaseUrlPattern, 'https://[PROJECT].supabase.co');
  }

  List<DiagnosticLogEntry> get entries => List.unmodifiable(_entries);

  void record(DiagnosticSeverity severity, String category, String rawMessage) {
    final sanitized = sanitize(rawMessage.trim());
    if (_entries.length >= maxEntries) {
      _entries.removeFirst();
    }
    _entries.addLast(
      DiagnosticLogEntry(
        timestampUtc: DateTime.now().toUtc(),
        severity: severity,
        category: category,
        message: sanitized,
      ),
    );
  }

  void recordInfo(String category, String message) =>
      record(DiagnosticSeverity.info, category, message);

  void recordWarning(String category, String message) =>
      record(DiagnosticSeverity.warning, category, message);

  void recordError(String category, Object error, [StackTrace? stackTrace]) {
    final stackFirstLine = stackTrace == null
        ? ''
        : ' (${stackTrace.toString().split('\n').first.trim()})';
    record(
      DiagnosticSeverity.error,
      category,
      '${error.runtimeType}: $error$stackFirstLine',
    );
  }

  void clear() => _entries.clear();

  /// Installs Flutter and platform-dispatcher uncaught error handlers once.
  void installGlobalHandlers() {
    if (_handlersInstalled) {
      return;
    }
    _handlersInstalled = true;

    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      recordError('flutter_framework', details.exception, details.stack);
      if (kDebugMode && previousFlutterError != null) {
        previousFlutterError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      recordError('platform_dispatcher', error, stack);
      return !kDebugMode;
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      recordError('widget_error_boundary', details.exception, details.stack);
      return const _SafeRenderFallbackCard();
    };
  }

  /// Generates a share-safe diagnostics summary with zero tokens or emails.
  String buildSanitizedReport({
    required String platformName,
    required String safeHostLabel,
    required int databaseSchemaVersion,
    required String backgroundSyncNote,
  }) {
    final buffer = StringBuffer()
      ..writeln('HabitFlow Diagnostics Report (Sanitized)')
      ..writeln('Generated (UTC): ${DateTime.now().toUtc().toIso8601String()}')
      ..writeln('Platform: $platformName')
      ..writeln('Database Schema Version: v$databaseSchemaVersion')
      ..writeln('Cloud Host: ${sanitize(safeHostLabel)}')
      ..writeln('Background Sync Policy: $backgroundSyncNote')
      ..writeln('Recorded Events (${_entries.length}):');

    if (_entries.isEmpty) {
      buffer.writeln(
        '- No runtime warnings or errors recorded in this session.',
      );
    } else {
      for (final entry in _entries) {
        buffer.writeln('- ${entry.formattedLine}');
      }
    }
    return buffer.toString();
  }
}

class _SafeRenderFallbackCard extends StatelessWidget {
  const _SafeRenderFallbackCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Material(
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Something went wrong rendering this section. Your local data remains safe.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final appDiagnosticsServiceProvider = Provider<AppDiagnosticsService>(
  (ref) => AppDiagnosticsService.instance,
);
