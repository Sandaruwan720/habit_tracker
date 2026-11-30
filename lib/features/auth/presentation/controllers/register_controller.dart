import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../domain/repositories/auth_repository.dart';

enum RegisterStatus { idle, loading, success, error }

/// ChangeNotifier that drives the registration screen UI.
class RegisterController extends ChangeNotifier {
  RegisterController(this._repo);

  final AuthRepository _repo;

  RegisterStatus _status = RegisterStatus.idle;
  String? _errorMessage;
  bool _obscurePassword = true;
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

  // ── Getters ─────────────────────────────────────────────────────────────────

  RegisterStatus get status => _status;
  String? get errorMessage => _errorMessage;
  bool get obscurePassword => _obscurePassword;
  bool get needsEmailConfirmation => _needsEmailConfirmation;
  bool get isLoading => _status == RegisterStatus.loading;
  bool get isSuccess => _status == RegisterStatus.success;

  // ── Actions ─────────────────────────────────────────────────────────────────

  void togglePasswordVisibility() {
    _obscurePassword = !_obscurePassword;
    _safeNotify();
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      _status = RegisterStatus.idle;
      _safeNotify();
    }
  }

  Future<void> signUp(String email, String password) async {
    _setLoading();
    _needsEmailConfirmation = false;
    try {
      await _repo.signUpWithEmail(email, password);
      _needsEmailConfirmation =
          Supabase.instance.client.auth.currentSession == null;
      _setSuccess();
    } catch (e) {
      _setError(_friendlyError(e));
    }
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────

  void _setLoading() {
    _status = RegisterStatus.loading;
    _errorMessage = null;
    _safeNotify();
  }

  void _setSuccess() {
    _status = RegisterStatus.success;
    _safeNotify();
  }

  void _setError(String message) {
    _status = RegisterStatus.error;
    _errorMessage = message;
    _safeNotify();
  }

  String _friendlyError(Object e) {
    debugPrint('[RegisterController] Auth error: $e');
    final msg = e.toString().toLowerCase();
    if (msg.contains('already registered') || msg.contains('already exists')) {
      return 'An account with this email already exists.';
    }
    if (msg.contains('weak password') || msg.contains('password')) {
      return 'Password is too weak. Use at least 8 characters.';
    }
    if (msg.contains('invalid email') || msg.contains('email_address_invalid')) {
      return 'Please enter a valid email address.';
    }
    if (msg.contains('rate limit') || msg.contains('too many requests')) {
      return 'Email rate limit reached. Please wait a bit or disable Confirm Email in Supabase Auth settings.';
    }
    if (msg.contains('network') || msg.contains('socket') || msg.contains('failed to fetch')) {
      return 'No internet connection. Check your network and retry.';
    }
    if (e is AuthException && e.message.isNotEmpty) {
      return e.message;
    }
    return 'Registration error: ${e.toString()}';
  }
}
