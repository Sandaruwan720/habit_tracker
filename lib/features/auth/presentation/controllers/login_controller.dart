import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/app_config.dart';
import '../../domain/repositories/auth_repository.dart';

enum LoginStatus { idle, loading, success, error }

/// ChangeNotifier that drives the entire login screen UI.
class LoginController extends ChangeNotifier {
  LoginController(this._repo);

  static const _kRememberMeKey = 'habitflow_remember_me';
  static const _kRememberedEmailKey = 'habitflow_remembered_email';

  final AuthRepository _repo;

  LoginStatus _status = LoginStatus.idle;
  String? _errorMessage;
  bool _rememberMe = false;
  bool _obscurePassword = true;
  String? _savedEmail;
  bool _needsEmailConfirmation = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  // ── Getters ────────────────────────────────────────────────────────────────

  LoginStatus get status => _status;
  String? get errorMessage => _errorMessage;
  bool get rememberMe => _rememberMe;
  bool get obscurePassword => _obscurePassword;
  String? get savedEmail => _savedEmail;
  bool get needsEmailConfirmation => _needsEmailConfirmation;
  bool get isLoading => _status == LoginStatus.loading;
  bool get isSuccess => _status == LoginStatus.success;

  // ── Actions ────────────────────────────────────────────────────────────────

  /// Loads persisted "Remember me" email if enabled.
  Future<String?> loadRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    _rememberMe = prefs.getBool(_kRememberMeKey) ?? false;
    _savedEmail = _rememberMe ? prefs.getString(_kRememberedEmailKey) : null;
    _safeNotify();
    return _savedEmail;
  }

  void toggleRememberMe() {
    _rememberMe = !_rememberMe;
    _safeNotify();
  }

  void togglePasswordVisibility() {
    _obscurePassword = !_obscurePassword;
    _safeNotify();
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      _status = LoginStatus.idle;
      _safeNotify();
    }
  }

  // ── Auth flows ─────────────────────────────────────────────────────────────

  Future<void> signIn(String email, String password) =>
      _signIn(email, password, saveRememberedEmail: true);

  /// Debug-only administrative test login for testing without manual typing.
  Future<void> signInAsAdmin() async {
    if (!kDebugMode || isLoading) return;
    _setLoading();
    try {
      await _repo.signInWithEmail(
        AppConfig.adminTestEmail,
        AppConfig.adminTestPassword,
      );
      _setSuccess();
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('invalid login') || msg.contains('invalid credentials')) {
        // Attempt first-time provisioning if the admin test account doesn't exist yet.
        try {
          await _repo.signUpWithEmail(
            AppConfig.adminTestEmail,
            AppConfig.adminTestPassword,
          );
          if (Supabase.instance.client.auth.currentSession != null) {
            _setSuccess();
          } else {
            _setError(
              'Admin account created, but email confirmation is ON. '
              'Confirm ${AppConfig.adminTestEmail} in Supabase Dashboard → Authentication → Users.',
            );
          }
        } catch (signUpError) {
          _setError(_friendlyError(signUpError));
        }
      } else {
        _setError(_friendlyError(e));
      }
    }
  }

  Future<void> _signIn(
    String email,
    String password, {
    required bool saveRememberedEmail,
  }) async {
    _setLoading();
    try {
      final trimmedEmail = email.trim();
      if (saveRememberedEmail) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_kRememberMeKey, _rememberMe);
        if (_rememberMe) {
          await prefs.setString(_kRememberedEmailKey, trimmedEmail);
        } else {
          await prefs.remove(_kRememberedEmailKey);
        }
      }
      await _repo.signInWithEmail(trimmedEmail, password);
      _setSuccess();
    } catch (e) {
      _setError(_friendlyError(e));
    }
  }

  Future<void> signInWithGoogle() async {
    _setLoading();
    try {
      await _repo.signInWithOAuth('google');
      _setSuccess();
    } catch (e) {
      _setError(_friendlyError(e));
    }
  }

  Future<void> signInWithApple() async {
    _setLoading();
    try {
      await _repo.signInWithOAuth('apple');
      _setSuccess();
    } catch (e) {
      _setError(_friendlyError(e));
    }
  }

  Future<void> signInWithMicrosoft() async {
    _setLoading();
    try {
      await _repo.signInWithOAuth('azure');
      _setSuccess();
    } catch (e) {
      _setError(_friendlyError(e));
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  Future<bool> resendConfirmation(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty) return false;
    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: trimmed,
      );
      return true;
    } catch (e) {
      _setError(_friendlyError(e));
      return false;
    }
  }

  void _setLoading() {
    _status = LoginStatus.loading;
    _errorMessage = null;
    _needsEmailConfirmation = false;
    _safeNotify();
  }

  void _setSuccess() {
    _status = LoginStatus.success;
    _needsEmailConfirmation = false;
    _safeNotify();
  }

  void _setError(String message) {
    _status = LoginStatus.error;
    _errorMessage = message;
    _safeNotify();
  }

  String _friendlyError(Object e) {
    debugPrint('[LoginController] Auth error: $e');
    final msg = e.toString().toLowerCase();
    if (msg.contains('provider is not enabled') ||
        msg.contains('unsupported provider')) {
      return 'This sign-in provider is not enabled in Supabase yet. Please use email and password, or enable it in Supabase Dashboard.';
    }
    if (msg.contains('invalid login') || msg.contains('invalid credentials')) {
      return 'Invalid email or password. Please try again.';
    }
    if (msg.contains('email not confirmed')) {
      _needsEmailConfirmation = true;
      return 'Please confirm your email before signing in.';
    }
    if (msg.contains('rate limit') || msg.contains('too many requests')) {
      return 'Too many attempts. Please wait a minute and try again.';
    }
    if (msg.contains('network') || msg.contains('socket') || msg.contains('failed to fetch')) {
      return 'No internet connection. Check your network and retry.';
    }
    if (e is AuthException && e.message.isNotEmpty) {
      return e.message;
    }
    return 'Login error: ${e.toString()}';
  }
}
