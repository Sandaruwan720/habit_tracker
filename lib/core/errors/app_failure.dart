import 'package:flutter/foundation.dart';

/// Base class for typed application failures across presentation, domain,
/// persistence, and synchronization layers.
@immutable
sealed class AppFailure implements Exception {
  const AppFailure({required this.userMessage, this.debugCode, this.cause});

  /// Safe message suitable for user-facing error banners and dialogs.
  final String userMessage;

  /// Non-sensitive diagnostic code for logs and telemetry.
  final String? debugCode;

  /// Optional underlying exception for internal diagnostics (never log secrets).
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType(code: ${debugCode ?? 'none'}, message: $userMessage)';
}

final class ValidationFailure extends AppFailure {
  const ValidationFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}

final class LocalDatabaseFailure extends AppFailure {
  const LocalDatabaseFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}

final class NetworkFailure extends AppFailure {
  const NetworkFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}

final class AuthenticationFailure extends AppFailure {
  const AuthenticationFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}

final class PermissionFailure extends AppFailure {
  const PermissionFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}

final class SyncFailure extends AppFailure {
  const SyncFailure({required super.userMessage, super.debugCode, super.cause});
}

final class ConflictFailure extends AppFailure {
  const ConflictFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}

final class StorageFailure extends AppFailure {
  const StorageFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}

final class ConfigurationFailure extends AppFailure {
  const ConfigurationFailure({
    required super.userMessage,
    super.debugCode,
    super.cause,
  });
}
