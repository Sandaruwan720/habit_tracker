import 'dart:async';
import 'dart:typed_data';

import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/domain/repositories/auth_repository.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:habitflow/features/profile/domain/repositories/profile_repository.dart';
import 'package:habitflow/services/image/avatar_picker_service.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthState? initialState})
    : _state = initialState ?? const AuthState.unauthenticated();

  final _controller = StreamController<AuthState>.broadcast();
  AuthState _state;

  bool signInShouldFailUnverified = false;
  bool requireVerificationOnSignUp = true;
  int resendCount = 0;
  int resetEmailCount = 0;
  int updatePasswordCount = 0;
  int signOutCount = 0;

  @override
  AuthState get currentState => _state;

  @override
  Stream<AuthState> watchAuthState() => _controller.stream;

  void emitState(AuthState next) {
    _state = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (signInShouldFailUnverified) {
      throw const AuthenticationFailure(
        userMessage: 'Please verify your email address before signing in.',
        debugCode: 'AUTH_EMAIL_NOT_VERIFIED',
      );
    }
    emitState(
      AuthState.authenticated(
        AuthUser(
          id: 'user-1',
          email: email.trim(),
          isEmailVerified: true,
          displayNameHint: 'Alex Morgan',
        ),
      ),
    );
  }

  @override
  Future<SignUpOutcome> registerWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final user = AuthUser(
      id: 'user-new',
      email: email.trim(),
      isEmailVerified: !requireVerificationOnSignUp,
      displayNameHint: displayName,
    );
    if (!requireVerificationOnSignUp) {
      emitState(AuthState.authenticated(user));
    }
    return SignUpOutcome(
      user: user,
      requiresEmailVerification: requireVerificationOnSignUp,
    );
  }

  @override
  Future<void> resendVerificationEmail({required String email}) async {
    resendCount++;
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    resetEmailCount++;
  }

  @override
  Future<void> updatePassword({required String newPassword}) async {
    updatePasswordCount++;
  }

  @override
  Future<void> refreshSession() async {}

  @override
  Future<void> signOut() async {
    signOutCount++;
    emitState(const AuthState.unauthenticated());
  }

  Future<void> dispose() async {
    await _controller.close();
  }
}

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({UserProfile? initialProfile, this.isFromCache = false})
    : _profile =
          initialProfile ??
          UserProfile(
            id: 'user-1',
            displayName: 'Alex Morgan',
            timezone: 'Asia/Colombo',
            locale: 'en',
            weekStartsOn: DateTime.monday,
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          );

  UserProfile _profile;
  bool isFromCache;
  int clearedCount = 0;

  @override
  Future<UserProfile?> getCachedProfile(String userId) async {
    return _profile.id == userId ? _profile : null;
  }

  @override
  Future<ProfileLoadResult> loadProfile({
    required String userId,
    String? fallbackDisplayName,
    String? fallbackEmail,
  }) async {
    return ProfileLoadResult(profile: _profile, isFromCache: isFromCache);
  }

  @override
  Future<UserProfile> updateProfile(UserProfile profile) async {
    _profile = profile.copyWith(updatedAt: DateTime.now().toUtc());
    return _profile;
  }

  @override
  Future<String?> getSignedAvatarUrl(String avatarPath) async {
    return null;
  }

  @override
  Future<UserProfile> uploadAvatar({
    required UserProfile profile,
    required Uint8List bytes,
    required String fileExtension,
  }) async {
    _profile = profile.copyWith(
      avatarPath: '${profile.id}/avatar_test.$fileExtension',
      updatedAt: DateTime.now().toUtc(),
    );
    return _profile;
  }

  @override
  Future<UserProfile> removeAvatar(UserProfile profile) async {
    _profile = profile.copyWith(
      clearAvatarPath: true,
      updatedAt: DateTime.now().toUtc(),
    );
    return _profile;
  }

  @override
  Future<void> clearCachedProfile(String userId) async {
    clearedCount++;
  }
}

class FakeAvatarPickerService implements AvatarPickerService {
  FakeAvatarPickerService({this.nextImage});

  PickedAvatarImage? nextImage;

  @override
  Future<PickedAvatarImage?> pickFromGallery() async => nextImage;
}
