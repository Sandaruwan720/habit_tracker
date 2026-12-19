import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/features/authentication/data/repositories/supabase_auth_repository.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/domain/repositories/auth_repository.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';

/// Overridden during bootstrap when Supabase is configured and initialized.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return UnconfiguredAuthRepository();
});

/// Reactive authentication stream consumed across routing and feature providers.
final authStateStreamProvider = StreamProvider<AuthState>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return repository.watchAuthState();
});

/// Synchronous accessor for the latest known [AuthState] (avoids async flicker
/// on startup because `AuthRepository.currentState` reads persisted local session).
final currentAuthStateProvider = Provider<AuthState>((ref) {
  final streamed = ref.watch(authStateStreamProvider).asData?.value;
  if (streamed != null) {
    return streamed;
  }
  return ref.watch(authRepositoryProvider).currentState;
});

/// ChangeNotifier bridge so GoRouter refreshes redirects immediately whenever
/// Supabase Auth state changes.
class AuthRouterRefreshNotifier extends ChangeNotifier {
  AuthRouterRefreshNotifier(this._ref) {
    _ref.listen<AuthState>(currentAuthStateProvider, (_, _) {
      notifyListeners();
    });
  }

  final Ref _ref;
}

final authRouterRefreshNotifierProvider = Provider<AuthRouterRefreshNotifier>((
  ref,
) {
  final notifier = AuthRouterRefreshNotifier(ref);
  ref.onDispose(notifier.dispose);
  return notifier;
});

/// Controller for authentication form actions (sign-in, registration,
/// verification resend, password reset, password update, sign-out).
class AuthActionController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  static String? validateEmail(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) {
      return 'Please enter your email address.';
    }
    final emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (!emailPattern.hasMatch(value)) {
      return 'Please enter a valid email address.';
    }
    return null;
  }

  static String? validatePassword(String? raw, {bool requireStrong = false}) {
    final value = raw ?? '';
    if (value.isEmpty) {
      return 'Please enter a password.';
    }
    if (requireStrong && value.length < 8) {
      return 'Password must be at least 8 characters long.';
    }
    return null;
  }

  Future<bool> signIn({required String email, required String password}) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authRepositoryProvider)
          .signInWithEmail(email: email, password: password);
    });
    state = result;
    return !result.hasError;
  }

  Future<SignUpOutcome?> register({
    required String email,
    required String password,
    String? displayName,
  }) async {
    state = const AsyncLoading();
    try {
      final outcome = await ref
          .read(authRepositoryProvider)
          .registerWithEmail(
            email: email,
            password: password,
            displayName: displayName,
          );
      state = const AsyncData(null);
      return outcome;
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      return null;
    }
  }

  Future<bool> resendVerificationEmail({required String email}) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authRepositoryProvider)
          .resendVerificationEmail(email: email);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> sendPasswordResetEmail({required String email}) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref
          .read(authRepositoryProvider)
          .sendPasswordResetEmail(email: email);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> updatePassword({required String newPassword}) async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      if (newPassword.length < 8) {
        throw const ValidationFailure(
          userMessage: 'New password must be at least 8 characters long.',
          debugCode: 'PASSWORD_TOO_SHORT',
        );
      }
      await ref
          .read(authRepositoryProvider)
          .updatePassword(newPassword: newPassword);
    });
    state = result;
    return !result.hasError;
  }

  Future<bool> signOut() async {
    state = const AsyncLoading();
    final currentUserId = ref.read(currentAuthStateProvider).user?.id;
    final result = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).signOut();
      if (currentUserId != null) {
        var hasPending = false;
        try {
          final pending = await ref
              .read(outboxLocalRepositoryProvider)
              .getPendingCount(currentUserId);
          hasPending = pending > 0;
        } catch (_) {
          hasPending = false;
        }
        // Only clear cached profile when no pending outbox mutations exist;
        // pending local changes stay isolated to `currentUserId` until synced (§10.9).
        if (!hasPending) {
          await ref
              .read(profileRepositoryProvider)
              .clearCachedProfile(currentUserId);
        }
      }
    });
    state = result;
    return !result.hasError;
  }

  void clearError() {
    if (state.hasError) {
      state = const AsyncData(null);
    }
  }

  /// Extracts a safe user-facing error message from the controller state.
  String? get errorMessage {
    final err = state.error;
    if (err == null) {
      return null;
    }
    if (err is AppFailure) {
      return err.userMessage;
    }
    return 'Unable to complete authentication request.';
  }
}

final authActionControllerProvider =
    NotifierProvider<AuthActionController, AsyncValue<void>>(
      AuthActionController.new,
    );
