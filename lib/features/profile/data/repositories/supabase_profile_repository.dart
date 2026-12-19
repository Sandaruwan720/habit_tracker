import 'dart:typed_data';

import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/features/profile/data/datasources/local_profile_cache.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:habitflow/features/profile/domain/repositories/profile_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Supabase-backed implementation of [ProfileRepository] with owner-scoped
/// Storage access and offline read fallback via [LocalProfileCache].
class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository(this._client, this._localCache);

  static const String _profilesTable = 'profiles';
  static const String _avatarsBucket = 'avatars';
  static const int maxAvatarBytes = 5 * 1024 * 1024;
  static const Set<String> allowedExtensions = {'png', 'jpg', 'jpeg', 'webp'};

  final sb.SupabaseClient _client;
  final LocalProfileCache _localCache;

  @override
  Future<UserProfile?> getCachedProfile(String userId) async {
    return _localCache.read(userId);
  }

  @override
  Future<ProfileLoadResult> loadProfile({
    required String userId,
    String? fallbackDisplayName,
    String? fallbackEmail,
  }) async {
    try {
      final row = await _client
          .from(_profilesTable)
          .select()
          .eq('id', userId)
          .maybeSingle();

      if (row != null) {
        final profile = UserProfile.fromJson(row);
        await _localCache.write(profile);
        return ProfileLoadResult(profile: profile, isFromCache: false);
      }

      final defaultName = _resolveDefaultDisplayName(
        fallbackDisplayName: fallbackDisplayName,
        fallbackEmail: fallbackEmail,
      );

      final inserted = await _client
          .from(_profilesTable)
          .upsert({'id': userId, 'display_name': defaultName})
          .select()
          .single();

      final created = UserProfile.fromJson(inserted);
      await _localCache.write(created);
      return ProfileLoadResult(profile: created, isFromCache: false);
    } catch (error) {
      final failure = SupabaseClientService.mapError(error);
      if (failure is NetworkFailure) {
        final cached = await _localCache.read(userId);
        if (cached != null) {
          return ProfileLoadResult(profile: cached, isFromCache: true);
        }
      }
      throw failure;
    }
  }

  @override
  Future<UserProfile> updateProfile(UserProfile profile) async {
    final trimmedName = profile.displayName.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure(
        userMessage: 'Display name cannot be empty.',
        debugCode: 'PROFILE_EMPTY_NAME',
      );
    }
    if (trimmedName.length > 80) {
      throw const ValidationFailure(
        userMessage: 'Display name must be 80 characters or fewer.',
        debugCode: 'PROFILE_NAME_TOO_LONG',
      );
    }
    if (profile.weekStartsOn < 1 || profile.weekStartsOn > 7) {
      throw const ValidationFailure(
        userMessage: 'Week start day must be between Monday and Sunday.',
        debugCode: 'PROFILE_INVALID_WEEK_START',
      );
    }

    try {
      final updatedRow = await _client
          .from(_profilesTable)
          .upsert({
            'id': profile.id,
            'display_name': trimmedName,
            'avatar_path': profile.avatarPath,
            'timezone': profile.timezone.trim(),
            'locale': profile.locale.trim(),
            'week_starts_on': profile.weekStartsOn,
          })
          .select()
          .single();

      final updated = UserProfile.fromJson(updatedRow);
      await _localCache.write(updated);
      return updated;
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<String?> getSignedAvatarUrl(String avatarPath) async {
    if (avatarPath.trim().isEmpty) {
      return null;
    }
    try {
      return await _client.storage
          .from(_avatarsBucket)
          .createSignedUrl(avatarPath, 3600);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<UserProfile> uploadAvatar({
    required UserProfile profile,
    required Uint8List bytes,
    required String fileExtension,
  }) async {
    final ext = fileExtension.trim().toLowerCase().replaceFirst('.', '');
    if (!allowedExtensions.contains(ext)) {
      throw const ValidationFailure(
        userMessage: 'Please select a PNG, JPG, or WEBP image.',
        debugCode: 'AVATAR_INVALID_TYPE',
      );
    }
    if (bytes.isEmpty || bytes.length > maxAvatarBytes) {
      throw const ValidationFailure(
        userMessage: 'Avatar image must be smaller than 5 MB.',
        debugCode: 'AVATAR_TOO_LARGE',
      );
    }

    final mimeType = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

    final objectPath =
        '${profile.id}/avatar_${DateTime.now().toUtc().millisecondsSinceEpoch}.$ext';
    final previousPath = profile.avatarPath;

    try {
      await _client.storage
          .from(_avatarsBucket)
          .uploadBinary(
            objectPath,
            bytes,
            fileOptions: sb.FileOptions(contentType: mimeType, upsert: false),
          );

      final updatedRow = await _client
          .from(_profilesTable)
          .update({'avatar_path': objectPath})
          .eq('id', profile.id)
          .select()
          .single();

      if (previousPath != null &&
          previousPath.isNotEmpty &&
          previousPath != objectPath) {
        try {
          await _client.storage.from(_avatarsBucket).remove([previousPath]);
        } catch (_) {
          // Best-effort cleanup of replaced avatar file.
        }
      }

      final updated = UserProfile.fromJson(updatedRow);
      await _localCache.write(updated);
      return updated;
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<UserProfile> removeAvatar(UserProfile profile) async {
    final existingPath = profile.avatarPath;
    try {
      final updatedRow = await _client
          .from(_profilesTable)
          .update({'avatar_path': null})
          .eq('id', profile.id)
          .select()
          .single();

      if (existingPath != null && existingPath.isNotEmpty) {
        try {
          await _client.storage.from(_avatarsBucket).remove([existingPath]);
        } catch (_) {
          // Best-effort cleanup; profile DB reference is already cleared.
        }
      }

      final updated = UserProfile.fromJson(updatedRow);
      await _localCache.write(updated);
      return updated;
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }

  @override
  Future<void> clearCachedProfile(String userId) async {
    await _localCache.clear(userId);
  }

  static String _resolveDefaultDisplayName({
    String? fallbackDisplayName,
    String? fallbackEmail,
  }) {
    if (fallbackDisplayName != null && fallbackDisplayName.trim().isNotEmpty) {
      return fallbackDisplayName.trim();
    }
    if (fallbackEmail != null && fallbackEmail.contains('@')) {
      final prefix = fallbackEmail.split('@').first.trim();
      if (prefix.isNotEmpty) {
        return prefix;
      }
    }
    return 'HabitFlow User';
  }
}

/// Safe fallback repository when Supabase is not configured yet.
class UnconfiguredProfileRepository implements ProfileRepository {
  @override
  Future<UserProfile?> getCachedProfile(String userId) async => null;

  @override
  Future<ProfileLoadResult> loadProfile({
    required String userId,
    String? fallbackDisplayName,
    String? fallbackEmail,
  }) async {
    throw const ConfigurationFailure(
      userMessage: 'Supabase is not configured.',
      debugCode: 'SUPABASE_NOT_CONFIGURED',
    );
  }

  @override
  Future<UserProfile> updateProfile(UserProfile profile) async {
    throw const ConfigurationFailure(
      userMessage: 'Supabase is not configured.',
      debugCode: 'SUPABASE_NOT_CONFIGURED',
    );
  }

  @override
  Future<String?> getSignedAvatarUrl(String avatarPath) async => null;

  @override
  Future<UserProfile> uploadAvatar({
    required UserProfile profile,
    required Uint8List bytes,
    required String fileExtension,
  }) async {
    throw const ConfigurationFailure(
      userMessage: 'Supabase is not configured.',
      debugCode: 'SUPABASE_NOT_CONFIGURED',
    );
  }

  @override
  Future<UserProfile> removeAvatar(UserProfile profile) async {
    throw const ConfigurationFailure(
      userMessage: 'Supabase is not configured.',
      debugCode: 'SUPABASE_NOT_CONFIGURED',
    );
  }

  @override
  Future<void> clearCachedProfile(String userId) async {}
}
