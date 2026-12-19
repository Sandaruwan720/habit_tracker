import 'dart:async';
import 'dart:math';

import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';

enum SyncFailureKind {
  transientNetwork,
  authExpired,
  schemaMissing,
  permanentValidationOrPermission,
}

class SyncFailureClassification {
  const SyncFailureClassification({
    required this.kind,
    required this.userMessage,
    required this.isPermanent,
    this.nextRetryAt,
  });

  final SyncFailureKind kind;
  final String userMessage;
  final bool isPermanent;
  final DateTime? nextRetryAt;
}

/// Classifies sync errors into transient vs. permanent/auth buckets and computes
/// capped exponential backoff delays with jitter (§10.4).
class SyncRetryPolicy {
  SyncRetryPolicy({
    this.baseDelay = const Duration(seconds: 5),
    this.maxDelay = const Duration(minutes: 15),
    this.maxTransientAttempts = 12,
    Random? random,
  }) : _random = random ?? Random();

  final Duration baseDelay;
  final Duration maxDelay;
  final int maxTransientAttempts;
  final Random _random;

  SyncFailureClassification classify(
    Object error, {
    required int currentAttempts,
    DateTime? now,
  }) {
    final mapped = SupabaseClientService.mapError(error);
    final effectiveNow = (now ?? DateTime.now()).toUtc();

    if (mapped is AuthenticationFailure) {
      return SyncFailureClassification(
        kind: SyncFailureKind.authExpired,
        userMessage: mapped.userMessage,
        isPermanent: false,
        nextRetryAt: null,
      );
    }

    if (mapped is ConfigurationFailure) {
      return SyncFailureClassification(
        kind: SyncFailureKind.schemaMissing,
        userMessage: mapped.userMessage,
        isPermanent: false,
        nextRetryAt: effectiveNow.add(const Duration(minutes: 2)),
      );
    }

    if (mapped is ValidationFailure || mapped is PermissionFailure) {
      return SyncFailureClassification(
        kind: SyncFailureKind.permanentValidationOrPermission,
        userMessage: mapped.userMessage,
        isPermanent: true,
      );
    }

    if (error is TimeoutException ||
        mapped is NetworkFailure ||
        mapped is SyncFailure) {
      if (currentAttempts + 1 >= maxTransientAttempts) {
        return SyncFailureClassification(
          kind: SyncFailureKind.transientNetwork,
          userMessage: mapped.userMessage,
          isPermanent: false,
          nextRetryAt: effectiveNow.add(maxDelay),
        );
      }
      return SyncFailureClassification(
        kind: SyncFailureKind.transientNetwork,
        userMessage: mapped.userMessage,
        isPermanent: false,
        nextRetryAt: effectiveNow.add(computeBackoff(currentAttempts)),
      );
    }

    // StorageFailure from unexpected Postgrest SQL error codes (e.g. constraint).
    final code = mapped.debugCode ?? '';
    if (mapped is StorageFailure &&
        (code.startsWith('POSTGREST_22') || code.startsWith('POSTGREST_23'))) {
      return SyncFailureClassification(
        kind: SyncFailureKind.permanentValidationOrPermission,
        userMessage: mapped.userMessage,
        isPermanent: true,
      );
    }

    return SyncFailureClassification(
      kind: SyncFailureKind.transientNetwork,
      userMessage: mapped.userMessage,
      isPermanent: false,
      nextRetryAt: effectiveNow.add(computeBackoff(currentAttempts)),
    );
  }

  Duration computeBackoff(int attempt) {
    final exponent = attempt.clamp(0, 8);
    final rawMs = baseDelay.inMilliseconds * (1 << exponent);
    final cappedMs = rawMs.clamp(
      baseDelay.inMilliseconds,
      maxDelay.inMilliseconds,
    );
    final jitterMs = (_random.nextDouble() * 0.25 * cappedMs).round();
    final totalMs = (cappedMs + jitterMs).clamp(
      baseDelay.inMilliseconds,
      maxDelay.inMilliseconds,
    );
    return Duration(milliseconds: totalMs);
  }
}
