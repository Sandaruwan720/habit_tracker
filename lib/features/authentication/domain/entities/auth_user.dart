import 'package:flutter/foundation.dart';

/// Authenticated user summary without tokens or password data.
@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.isEmailVerified,
    this.displayNameHint,
    this.createdAt,
  });

  final String id;
  final String email;
  final bool isEmailVerified;
  final String? displayNameHint;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AuthUser &&
            other.id == id &&
            other.email == email &&
            other.isEmailVerified == isEmailVerified &&
            other.displayNameHint == displayNameHint);
  }

  @override
  int get hashCode => Object.hash(id, email, isEmailVerified, displayNameHint);
}

/// Session lifecycle status consumed by GoRouter and UI layers.
enum AuthSessionStatus {
  unconfigured,
  unauthenticated,
  authenticated,
  passwordRecovery,
}

/// Reactive authentication state exposed by [AuthRepository].
@immutable
class AuthState {
  const AuthState({required this.status, this.user, this.configurationMessage});

  const AuthState.unconfigured({String? message})
    : this(
        status: AuthSessionStatus.unconfigured,
        configurationMessage: message,
      );

  const AuthState.unauthenticated()
    : this(status: AuthSessionStatus.unauthenticated);

  const AuthState.authenticated(AuthUser user)
    : this(status: AuthSessionStatus.authenticated, user: user);

  const AuthState.passwordRecovery(AuthUser user)
    : this(status: AuthSessionStatus.passwordRecovery, user: user);

  final AuthSessionStatus status;
  final AuthUser? user;
  final String? configurationMessage;

  bool get isAuthenticated =>
      status == AuthSessionStatus.authenticated ||
      status == AuthSessionStatus.passwordRecovery;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AuthState &&
            other.status == status &&
            other.user == user &&
            other.configurationMessage == configurationMessage);
  }

  @override
  int get hashCode => Object.hash(status, user, configurationMessage);
}

/// Outcome returned after registration so the UI can distinguish immediate
/// login vs pending email verification.
@immutable
class SignUpOutcome {
  const SignUpOutcome({
    required this.user,
    required this.requiresEmailVerification,
  });

  final AuthUser user;
  final bool requiresEmailVerification;
}
