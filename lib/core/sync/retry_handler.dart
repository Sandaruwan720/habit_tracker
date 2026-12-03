import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

enum SyncFailureKind {
  offline,
  timeout,
  serverTransient,
  authExpired,
  rlsDenied,
  missingTable,
  missingColumn,
  permanentValidation,
  unknown,
}

class SyncErrorClassification {
  const SyncErrorClassification({
    required this.kind,
    required this.isRetryable,
    required this.isConnectivityFailure,
    required this.userMessage,
    required this.sanitizedDetail,
  });

  final SyncFailureKind kind;
  final bool isRetryable;
  final bool isConnectivityFailure;
  final String userMessage;
  final String sanitizedDetail;
}

/// Classifies sync errors and computes exponential backoff with bounded jitter.
class RetryHandler {
  RetryHandler({
    this.baseDelay = const Duration(seconds: 5),
    this.maxDelay = const Duration(minutes: 30),
    this.maxTransientRetries = 8,
    Random? random,
  }) : _random = random ?? Random();

  final Duration baseDelay;
  final Duration maxDelay;
  final int maxTransientRetries;
  final Random _random;

  /// Computes next retry delay = min(maxDelay, baseDelay * 2^retryCount) + jitter.
  Duration computeBackoff(int retryCount) {
    final clampedAttempt = retryCount.clamp(0, 12);
    final expMs = baseDelay.inMilliseconds * (1 << clampedAttempt);
    final cappedMs = min(maxDelay.inMilliseconds, expMs);
    final jitterMax = max(1, (cappedMs * 0.25).round());
    final jitterMs = _random.nextInt(jitterMax);
    return Duration(milliseconds: cappedMs + jitterMs);
  }

  DateTime nextRetryTime(int retryCount, {DateTime? now}) {
    final ref = (now ?? DateTime.now()).toUtc();
    return ref.add(computeBackoff(retryCount));
  }

  bool canRetry(SyncErrorClassification classification, int currentRetryCount) {
    if (!classification.isRetryable) return false;
    return currentRetryCount < maxTransientRetries;
  }

  SyncErrorClassification classify(Object error) {
    if (error is TimeoutException) {
      return const SyncErrorClassification(
        kind: SyncFailureKind.timeout,
        isRetryable: true,
        isConnectivityFailure: true,
        userMessage: 'Connection timed out. Changes are saved locally and will retry.',
        sanitizedDetail: 'timeout',
      );
    }

    if (error is SocketException) {
      return const SyncErrorClassification(
        kind: SyncFailureKind.offline,
        isRetryable: true,
        isConnectivityFailure: true,
        userMessage: 'No internet connection. Changes are saved on this device.',
        sanitizedDetail: 'socket_exception',
      );
    }

    if (error is AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('expired') ||
          msg.contains('invalid jwt') ||
          error.statusCode == '401') {
        return const SyncErrorClassification(
          kind: SyncFailureKind.authExpired,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage: 'Session expired. Sign in again to resume cloud sync.',
          sanitizedDetail: 'auth_expired',
        );
      }
      return SyncErrorClassification(
        kind: SyncFailureKind.authExpired,
        isRetryable: false,
        isConnectivityFailure: false,
        userMessage: 'Authentication required to sync.',
        sanitizedDetail: 'auth_${error.statusCode ?? "error"}',
      );
    }

    if (error is StorageException) {
      final code = error.statusCode ?? '';
      final lower = error.message.toLowerCase();
      if (code == '403' ||
          code == '401' ||
          lower.contains('row-level security') ||
          lower.contains('unauthorized')) {
        return const SyncErrorClassification(
          kind: SyncFailureKind.rlsDenied,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage:
              'Storage access denied for profile image. Saved locally on this device.',
          sanitizedDetail: 'storage_rls_denied',
        );
      }
      if (code == '404' || lower.contains('bucket not found')) {
        return const SyncErrorClassification(
          kind: SyncFailureKind.missingTable,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage:
              'Profile image storage bucket not configured yet. Saved locally.',
          sanitizedDetail: 'storage_bucket_missing',
        );
      }
      if (code.startsWith('5') || code == '429' || code == '408') {
        return SyncErrorClassification(
          kind: SyncFailureKind.serverTransient,
          isRetryable: true,
          isConnectivityFailure: false,
          userMessage: 'Cloud storage busy. Image saved locally and will retry.',
          sanitizedDetail: 'storage_transient_$code',
        );
      }
    }

    if (error is PostgrestException) {
      final code = error.code ?? '';
      final lower = error.message.toLowerCase();

      if (code == '42501') {
        final match = RegExp(r'table "([^"]+)"').firstMatch(error.message);
        final table = match?.group(1);
        final target = table == null ? '' : ' on "$table"';
        return SyncErrorClassification(
          kind: SyncFailureKind.rlsDenied,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage:
              'Supabase RLS denied sync$target. Your changes are saved on this device.',
          sanitizedDetail: 'pg_42501${table != null ? "_$table" : ""}',
        );
      }

      if (code == 'PGRST205' ||
          code == '42P01' ||
          lower.contains('could not find the table')) {
        return SyncErrorClassification(
          kind: SyncFailureKind.missingTable,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage:
              'Cloud table not migrated yet. Local data is safely stored.',
          sanitizedDetail: 'missing_table_$code',
        );
      }

      if (code == 'PGRST204' || code == '42703') {
        return SyncErrorClassification(
          kind: SyncFailureKind.missingColumn,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage: 'Cloud schema mismatch ($code). Run latest migration.',
          sanitizedDetail: 'missing_col_$code',
        );
      }

      if (code == 'PGRST301' ||
          lower.contains('jwt expired') ||
          lower.contains('invalid jwt')) {
        return const SyncErrorClassification(
          kind: SyncFailureKind.authExpired,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage: 'Session expired. Sign in again to resume cloud sync.',
          sanitizedDetail: 'pg_jwt_expired',
        );
      }

      // 22xxx (invalid input), 23xxx (integrity/constraint violation)
      if (code.startsWith('22') || code.startsWith('23')) {
        return SyncErrorClassification(
          kind: SyncFailureKind.permanentValidation,
          isRetryable: false,
          isConnectivityFailure: false,
          userMessage:
              'Sync rejected invalid or conflicting data ($code). Saved locally.',
          sanitizedDetail: 'pg_constraint_$code',
        );
      }

      // 5xx / 429 / transient PostgREST
      if (code.startsWith('5') ||
          code == '429' ||
          code == '408' ||
          lower.contains('rate limit') ||
          lower.contains('too many requests')) {
        return SyncErrorClassification(
          kind: SyncFailureKind.serverTransient,
          isRetryable: true,
          isConnectivityFailure: false,
          userMessage: 'Cloud service busy. Changes saved locally and will retry.',
          sanitizedDetail: 'pg_transient_$code',
        );
      }

      return SyncErrorClassification(
        kind: SyncFailureKind.unknown,
        isRetryable: true,
        isConnectivityFailure: false,
        userMessage: 'Temporary sync issue. Local changes are safe.',
        sanitizedDetail: 'pg_$code',
      );
    }

    final raw = error.toString().toLowerCase();
    if (raw.contains('failed to fetch') ||
        raw.contains('clientexception') ||
        raw.contains('network') ||
        raw.contains('connection') ||
        raw.contains('socket') ||
        raw.contains('xmlhttprequest')) {
      return const SyncErrorClassification(
        kind: SyncFailureKind.offline,
        isRetryable: true,
        isConnectivityFailure: true,
        userMessage: 'Offline. Changes are saved locally and will sync automatically.',
        sanitizedDetail: 'network_unreachable',
      );
    }

    if (raw.contains('session expired') || raw.contains('not authenticated')) {
      return const SyncErrorClassification(
        kind: SyncFailureKind.authExpired,
        isRetryable: false,
        isConnectivityFailure: false,
        userMessage: 'Session expired. Sign in again to resume sync.',
        sanitizedDetail: 'session_unavailable',
      );
    }

    return const SyncErrorClassification(
      kind: SyncFailureKind.unknown,
      isRetryable: true,
      isConnectivityFailure: false,
      userMessage: 'Temporary sync error. Changes are saved on this device.',
      sanitizedDetail: 'unknown_error',
    );
  }
}
