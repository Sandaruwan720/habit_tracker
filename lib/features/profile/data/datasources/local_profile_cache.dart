import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/repositories/drift_mappers.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Account-isolated local profile cache backed by Drift SQLite (`local_profiles`)
/// in production, with in-memory/SharedPreferences adapters for unit tests.
abstract interface class LocalProfileCache {
  Future<UserProfile?> read(String userId);
  Future<void> write(UserProfile profile);
  Future<void> clear(String userId);
}

/// Drift-backed local profile cache persisted in `local_profiles`.
class DriftProfileCache implements LocalProfileCache {
  const DriftProfileCache(this._db);

  final AppDatabase _db;

  @override
  Future<UserProfile?> read(String userId) async {
    return _db.runSafe(() async {
      final row = await _db.accountDao.getLocalProfile(userId);
      return row == null ? null : DriftMappers.toUserProfile(row);
    }, fallbackMessage: 'Unable to read cached local profile.');
  }

  @override
  Future<void> write(UserProfile profile) async {
    await _db.runSafe(() async {
      await _db.accountDao.upsertLocalProfile(
        LocalProfilesCompanion(
          id: Value(profile.id),
          displayName: Value(profile.displayName),
          avatarPath: Value(profile.avatarPath),
          timezone: Value(profile.timezone),
          locale: Value(profile.locale),
          weekStartsOn: Value(profile.weekStartsOn),
          createdAt: Value(profile.createdAt.toUtc()),
          updatedAt: Value(profile.updatedAt.toUtc()),
          syncedAt: Value(DateTime.now().toUtc()),
        ),
      );
    }, fallbackMessage: 'Unable to write local profile cache.');
  }

  @override
  Future<void> clear(String userId) async {
    await _db.runSafe(() async {
      await (_db.delete(
        _db.localProfiles,
      )..where((t) => t.id.equals(userId))).go();
    }, fallbackMessage: 'Unable to clear local profile cache.');
  }
}

class SharedPreferencesProfileCache implements LocalProfileCache {
  const SharedPreferencesProfileCache(this._preferences);

  static const String _keyPrefix = 'habitflow.profile_cache.';

  final SharedPreferences _preferences;

  String _keyFor(String userId) => '$_keyPrefix$userId';

  @override
  Future<UserProfile?> read(String userId) async {
    final raw = _preferences.getString(_keyFor(userId));
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final profile = UserProfile.fromJson(decoded);
      if (profile.id != userId) {
        return null;
      }
      return profile;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(UserProfile profile) async {
    await _preferences.setString(
      _keyFor(profile.id),
      jsonEncode(profile.toJson()),
    );
  }

  @override
  Future<void> clear(String userId) async {
    await _preferences.remove(_keyFor(userId));
  }
}

class InMemoryProfileCache implements LocalProfileCache {
  final Map<String, UserProfile> _storage = {};

  @override
  Future<UserProfile?> read(String userId) async => _storage[userId];

  @override
  Future<void> write(UserProfile profile) async {
    _storage[profile.id] = profile;
  }

  @override
  Future<void> clear(String userId) async {
    _storage.remove(userId);
  }
}
