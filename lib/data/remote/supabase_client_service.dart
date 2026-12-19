import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/remote/network_error_classifier_stub.dart'
    if (dart.library.io) 'package:habitflow/data/remote/network_error_classifier_io.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lifecycle state of Supabase client initialization.
enum SupabaseInitPhase { unconfigured, initialized, failed }

@immutable
class SupabaseBootstrapState {
  const SupabaseBootstrapState({required this.phase, this.errorMessage});

  final SupabaseInitPhase phase;
  final String? errorMessage;

  bool get isReady => phase == SupabaseInitPhase.initialized;
}

/// Encapsulates `supabase_flutter` initialization and translates low-level
/// Supabase/network exceptions into sanitized [AppFailure] instances.
abstract final class SupabaseClientService {
  static Future<SupabaseBootstrapState> initializeIfConfigured(
    AppEnvironment environment,
  ) async {
    final validation = environment.validate();
    if (!validation.isConfigured) {
      return SupabaseBootstrapState(
        phase: SupabaseInitPhase.unconfigured,
        errorMessage: validation.issues.join(' '),
      );
    }

    try {
      await Supabase.initialize(
        url: environment.supabaseUrl,
        publishableKey: environment.supabasePublishableKey,
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
      return const SupabaseBootstrapState(phase: SupabaseInitPhase.initialized);
    } catch (error) {
      return SupabaseBootstrapState(
        phase: SupabaseInitPhase.failed,
        errorMessage: mapError(error).userMessage,
      );
    }
  }

  /// Maps Supabase, network, and storage errors into typed [AppFailure]s
  /// without ever exposing tokens, URLs, or keys.
  static AppFailure mapError(Object error) {
    if (error is AppFailure) {
      return error;
    }

    if (error is AuthException) {
      final message = error.message.toLowerCase();
      if (message.contains('email not confirmed') ||
          message.contains('not verified')) {
        return AuthenticationFailure(
          userMessage: 'Please verify your email address before signing in. Check your inbox or request a new verification link.',
          debugCode: 'AUTH_EMAIL_NOT_VERIFIED',
          cause: error,
        );
      }
      if (message.contains('invalid login credentials') ||
          message.contains('invalid credentials')) {
        return AuthenticationFailure(
          userMessage: 'Incorrect email or password. Please try again.',
          debugCode: 'AUTH_INVALID_CREDENTIALS',
          cause: error,
        );
      }
      if (message.contains('already registered') ||
          message.contains('user already exists')) {
        return AuthenticationFailure(
          userMessage: 'An account with this email already exists.',
          debugCode: 'AUTH_USER_EXISTS',
          cause: error,
        );
      }
      if (message.contains('rate limit') ||
          message.contains('too many requests')) {
        return AuthenticationFailure(
          userMessage: 'Too many requests right now. Please wait a moment and try again.',
          debugCode: 'AUTH_RATE_LIMITED',
          cause: error,
        );
      }
      if (message.contains('same_password') ||
          message.contains('should be different')) {
        return ValidationFailure(
          userMessage: 'Please choose a new password different from your current password.',
          debugCode: 'AUTH_SAME_PASSWORD',
          cause: error,
        );
      }
      if (message.contains('network') ||
          message.contains('socket') ||
          message.contains('connection') ||
          message.contains('failed host lookup')) {
        return NetworkFailure(
          userMessage: 'Unable to reach the authentication server. Check your internet connection and try again.',
          debugCode: 'AUTH_NETWORK_ERROR',
          cause: error,
        );
      }
      return AuthenticationFailure(
        userMessage: error.message.isNotEmpty
            ? error.message
            : 'Authentication could not be completed.',
        debugCode: 'AUTH_ERROR_${error.statusCode ?? 'UNKNOWN'}',
        cause: error,
      );
    }

    if (error is PostgrestException) {
      if (error.code == '42501' || error.code == 'PGRST301') {
        return PermissionFailure(
          userMessage:
              'You do not have permission to access or update this record.',
          debugCode: 'RLS_DENIED_${error.code}',
          cause: error,
        );
      }
      if (error.code == 'PGRST205') {
        return ConfigurationFailure(
          userMessage: 'The cloud profiles table is not deployed yet. Apply the Phase 1 SQL migration in Supabase first.',
          debugCode: 'SCHEMA_MISSING_PROFILES',
          cause: error,
        );
      }
      return StorageFailure(
        userMessage: 'Cloud database request failed. Please try again.',
        debugCode: 'POSTGREST_${error.code ?? 'ERROR'}',
        cause: error,
      );
    }

    if (error is StorageException) {
      final status = error.statusCode;
      if (status == '403' || status == '401') {
        return PermissionFailure(
          userMessage: 'Avatar storage permission denied. Ensure the Phase 1 storage RLS migration is applied.',
          debugCode: 'STORAGE_PERMISSION_$status',
          cause: error,
        );
      }
      if (status == '404') {
        return StorageFailure(
          userMessage: 'Requested avatar file or bucket was not found.',
          debugCode: 'STORAGE_NOT_FOUND',
          cause: error,
        );
      }
      return StorageFailure(
        userMessage: error.message.isNotEmpty
            ? error.message
            : 'File storage operation failed.',
        debugCode: 'STORAGE_ERROR_${status ?? 'UNKNOWN'}',
        cause: error,
      );
    }

    if (isPlatformSocketException(error) || error is TimeoutException) {
      return NetworkFailure(
        userMessage: 'Network connection is unavailable. Please verify your internet connection and retry.',
        debugCode: 'NETWORK_UNREACHABLE',
        cause: error,
      );
    }

    return AuthenticationFailure(
      userMessage: 'An unexpected error occurred. Please try again.',
      debugCode: 'UNEXPECTED_ERROR',
      cause: error,
    );
  }
}
