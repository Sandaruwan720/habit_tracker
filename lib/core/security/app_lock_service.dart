import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local salted SHA-256 PIN lock manager isolated per user ID.
class AppLockService {
  static String _hashKey(String userId) => 'habitflow_pin_hash_$userId';
  static String _saltKey(String userId) => 'habitflow_pin_salt_$userId';

  static String _hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt::$pin');
    return sha256.convert(bytes).toString();
  }

  static String _generateSalt() {
    final rand = Random.secure();
    final values = List<int>.generate(16, (_) => rand.nextInt(256));
    return base64UrlEncode(values);
  }

  Future<bool> hasPin(String userId) async {
    final sp = await SharedPreferences.getInstance();
    final hash = sp.getString(_hashKey(userId));
    return hash != null && hash.isNotEmpty;
  }

  Future<void> setPin({required String userId, required String pin}) async {
    if (pin.length < 4 || pin.length > 8) {
      throw ArgumentError('PIN must be 4 to 8 digits.');
    }
    final sp = await SharedPreferences.getInstance();
    final salt = _generateSalt();
    await sp.setString(_saltKey(userId), salt);
    await sp.setString(_hashKey(userId), _hashPin(pin, salt));
  }

  Future<bool> verifyPin({required String userId, required String pin}) async {
    final sp = await SharedPreferences.getInstance();
    final salt = sp.getString(_saltKey(userId));
    final expectedHash = sp.getString(_hashKey(userId));
    if (salt == null || expectedHash == null) return false;
    return _hashPin(pin, salt) == expectedHash;
  }

  Future<void> clearPin(String userId) async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_hashKey(userId));
    await sp.remove(_saltKey(userId));
  }
}
