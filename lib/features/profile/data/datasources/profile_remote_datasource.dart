import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_profile_model.dart';

class ProfileRemoteDatasource {
  SupabaseClient get _client => Supabase.instance.client;
  static const Duration _requestTimeout = Duration(seconds: 15);
  static const String avatarsBucket = 'avatars';

  String? get currentUserId => _client.auth.currentUser?.id;

  Future<UserProfileModel?> fetchProfile(String userId) async {
    final rows = await _client
        .from('profiles')
        .select()
        .eq('user_id', userId)
        .limit(1)
        .timeout(_requestTimeout);
    if ((rows as List).isEmpty) return null;
    final user = _client.auth.currentUser;
    final createdAt =
        user?.createdAt != null ? DateTime.tryParse(user!.createdAt) : null;
    return UserProfileModel.fromSupabase(
      Map<String, dynamic>.from(rows.first as Map),
      email: user?.email ?? '',
      accountCreatedAt: createdAt,
    );
  }

  Future<void> upsertProfile(UserProfileModel profile) async {
    try {
      await _client
          .from('profiles')
          .upsert(
            profile.toSupabaseMap(includeExtended: true),
            onConflict: 'user_id',
          )
          .timeout(_requestTimeout);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST204' || e.code == '42703') {
        await _client
            .from('profiles')
            .upsert(
              profile.toSupabaseMap(includeExtended: false),
              onConflict: 'user_id',
            )
            .timeout(_requestTimeout);
        return;
      }
      rethrow;
    }
  }

  /// Uploads avatar bytes to user-scoped path `<userId>/avatar_<timestamp>.png`.
  Future<String> uploadAvatar({
    required String userId,
    required Uint8List bytes,
    String extension = 'png',
  }) async {
    final ts = DateTime.now().toUtc().millisecondsSinceEpoch;
    final objectPath = '$userId/avatar_$ts.$extension';
    await _client.storage
        .from(avatarsBucket)
        .uploadBinary(
          objectPath,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/png',
            upsert: true,
          ),
        )
        .timeout(_requestTimeout);
    return objectPath;
  }

  Future<void> deleteAvatarObject(String objectPath) async {
    if (objectPath.trim().isEmpty) return;
    await _client.storage
        .from(avatarsBucket)
        .remove([objectPath])
        .timeout(_requestTimeout);
  }

  /// Downloads private avatar bytes via authenticated Storage access for local caching.
  Future<Uint8List?> downloadAvatarBytes(String objectPath) async {
    if (objectPath.trim().isEmpty) return null;
    try {
      final bytes = await _client.storage
          .from(avatarsBucket)
          .download(objectPath)
          .timeout(_requestTimeout);
      return bytes;
    } catch (_) {
      return null;
    }
  }
}
