import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/entities/user_entity.dart';

/// Talks directly to Supabase Auth for sign-in, sign-up, and OAuth flows.
class AuthRemoteDatasource {
  final SupabaseClient _client = Supabase.instance.client;

  // ---------------------------------------------------------------------------
  // Email / Password
  // ---------------------------------------------------------------------------

  Future<UserEntity> signInWithEmail(String email, String password) async {
    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    return _mapUser(response.user!);
  }

  Future<UserEntity> signUpWithEmail(String email, String password) async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
    );
    return _mapUser(response.user!);
  }

  // ---------------------------------------------------------------------------
  // OAuth (Google / Apple / Microsoft)
  // ---------------------------------------------------------------------------

  /// Opens the OAuth provider's consent screen in the system browser.
  ///
  /// [provider] must be one of: 'google', 'apple', 'azure'
  ///
  /// ⚠️  Each provider must be enabled in:
  ///     Supabase Dashboard → Authentication → Providers
  Future<void> signInWithOAuth(String provider) async {
    final OAuthProvider oauthProvider = _resolveProvider(provider);
    await _client.auth.signInWithOAuth(
      oauthProvider,
      redirectTo: kIsWeb
          ? Uri.base.resolve('.').toString()
          : 'io.supabase.habitflow://login-callback/',
    );
  }

  // ---------------------------------------------------------------------------
  // Account & Security Operations (Require active internet & auth session)
  // ---------------------------------------------------------------------------

  Future<void> reauthenticateWithPassword({
    required String email,
    required String password,
  }) async {
    await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  Future<void> updateEmail(String newEmail) async {
    await _client.auth.updateUser(UserAttributes(email: newEmail.trim()));
  }

  Future<void> resendEmailChangeConfirmation(String pendingEmail) async {
    await _client.auth.resend(
      type: OtpType.emailChange,
      email: pendingEmail.trim(),
    );
  }

  Future<void> updatePassword(String newPassword) async {
    await _client.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await _client.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> signOutOtherDevices() async {
    await _client.auth.signOut(scope: SignOutScope.others);
  }

  Future<void> deleteAccountServerSide() async {
    final res = await _client.functions.invoke('delete-account');
    if (res.status >= 400) {
      throw Exception(
        (res.data is Map ? res.data['error'] : null) ??
            'Account deletion service unavailable (${res.status}).',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Session
  // ---------------------------------------------------------------------------

  Future<void> signOut() async => _client.auth.signOut();

  Future<UserEntity?> getCurrentUser() async {
    final user = _client.auth.currentUser;
    return user != null ? _mapUser(user) : null;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  UserEntity _mapUser(User user) => UserEntity(
        id: user.id,
        email: user.email ?? '',
        displayName: user.userMetadata?['full_name'] as String?,
        avatarUrl: user.userMetadata?['avatar_url'] as String?,
      );

  OAuthProvider _resolveProvider(String provider) {
    switch (provider) {
      case 'google':
        return OAuthProvider.google;
      case 'apple':
        return OAuthProvider.apple;
      case 'azure':
        return OAuthProvider.azure;
      default:
        throw ArgumentError('Unknown OAuth provider: $provider');
    }
  }
}
