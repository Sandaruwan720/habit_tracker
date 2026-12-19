import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/domain/repositories/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Redirect URI used on mobile platforms for email verification / password recovery.
const String kAuthCallbackRedirectUri = 'habitflow://auth-callback';

/// Supabase-backed implementation of [AuthRepository] relying exclusively on
/// the official `supabase_flutter` SDK session store.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final sb.SupabaseClient _client;

  @override
  AuthState get currentState {
    final session = _client.auth.currentSession;
    final user = session?.user ?? _client.auth.currentUser;
    if (session == null || user == null) {
      return const AuthState.unauthenticated();
    }
    return AuthState.authenticated(_mapUser(user));
  }

  @override
  Stream<AuthState> watchAuthState() async* {
    yield currentState;
    await for (final event in _client.auth.onAuthStateChange) {
      final session = event.session;
      final user = session?.user ?? _client.auth.currentUser;
      if (event.event == sb.AuthChangeEvent.passwordRecovery && user != null) {
        yield AuthState.passwordRecovery(_mapUser(user));
      } else if (event.event == sb.AuthChangeEvent.signedOut ||
          session == null ||
          user == null) {
        yield const AuthState.unauthenticated();
      } else {
        yield AuthState.authenticated(_mapUser(user));
      }
    }
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (response.session == null || response.user == null) {
        throw const AuthenticationFailure(
          userMessage: 'Sign-in did not return an active session.',
          debugCode: 'AUTH_NO_SESSION',
        );
      }
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<SignUpOutcome> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    try {
      final trimmedName = displayName?.trim();
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: _platformRedirectUri(),
        data: trimmedName != null && trimmedName.isNotEmpty
            ? {'display_name': trimmedName}
            : null,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthenticationFailure(
          userMessage: 'Registration did not create an account.',
          debugCode: 'AUTH_SIGNUP_NO_USER',
        );
      }
      final mapped = _mapUser(user);
      final requiresVerification =
          response.session == null || !mapped.isEmailVerified;
      return SignUpOutcome(
        user: mapped,
        requiresEmailVerification: requiresVerification,
      );
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {
    try {
      await _client.auth.resend(
        type: sb.OtpType.signup,
        email: email.trim(),
        emailRedirectTo: _platformRedirectUri(),
      );
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: _platformRedirectUri(),
      );
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<void> updatePassword({required String newPassword}) async {
    try {
      await _client.auth.updateUser(sb.UserAttributes(password: newPassword));
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<void> refreshSession() async {
    try {
      await _client.auth.refreshSession();
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  static String? _platformRedirectUri() {
    if (kIsWeb) {
      return null;
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => kAuthCallbackRedirectUri,
      _ => null,
    };
  }

  static AuthUser _mapUser(sb.User user) {
    final metadata = user.userMetadata;
    final rawName =
        metadata?['display_name']?.toString() ??
        metadata?['full_name']?.toString();
    final createdAt = DateTime.tryParse(user.createdAt);
    return AuthUser(
      id: user.id,
      email: user.email ?? '',
      isEmailVerified: user.emailConfirmedAt != null,
      displayNameHint: rawName,
      createdAt: createdAt,
    );
  }
}

/// Safe fallback repository when Supabase configuration is absent or failed to
/// initialize, keeping app startup crash-free and tests isolated.
class UnconfiguredAuthRepository implements AuthRepository {
  UnconfiguredAuthRepository([this.reason]);

  final String? reason;

  ConfigurationFailure _failure() => ConfigurationFailure(
    userMessage: reason ?? 'Supabase configuration is missing. Provide SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY first.',
    debugCode: 'SUPABASE_NOT_CONFIGURED',
  );

  @override
  AuthState get currentState => AuthState.unconfigured(message: reason);

  @override
  Stream<AuthState> watchAuthState() => Stream.value(currentState);

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async => throw _failure();

  @override
  Future<SignUpOutcome> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async => throw _failure();

  @override
  Future<void> resendVerificationEmail({required String email}) async =>
      throw _failure();

  @override
  Future<void> sendPasswordResetEmail({required String email}) async =>
      throw _failure();

  @override
  Future<void> updatePassword({required String newPassword}) async =>
      throw _failure();

  @override
  Future<void> refreshSession() async => throw _failure();

  @override
  Future<void> signOut() async {}
}
