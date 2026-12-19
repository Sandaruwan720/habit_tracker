import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';

/// Contract for user authentication and Supabase session lifecycle.
abstract interface class AuthRepository {
  AuthState get currentState;

  Stream<AuthState> watchAuthState();

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  Future<SignUpOutcome> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  });

  Future<void> resendVerificationEmail({required String email});

  Future<void> sendPasswordResetEmail({required String email});

  Future<void> updatePassword({required String newPassword});

  Future<void> refreshSession();

  Future<void> signOut();
}
