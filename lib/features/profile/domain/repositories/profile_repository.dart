import 'dart:typed_data';

import 'package:habitflow/features/profile/domain/entities/user_profile.dart';

/// Contract for loading and updating the authenticated user's profile and
/// private avatar storage.
abstract interface class ProfileRepository {
  Future<UserProfile?> getCachedProfile(String userId);

  Future<ProfileLoadResult> loadProfile({
    required String userId,
    String? fallbackDisplayName,
    String? fallbackEmail,
  });

  Future<UserProfile> updateProfile(UserProfile profile);

  Future<String?> getSignedAvatarUrl(String avatarPath);

  Future<UserProfile> uploadAvatar({
    required UserProfile profile,
    required Uint8List bytes,
    required String fileExtension,
  });

  Future<UserProfile> removeAvatar(UserProfile profile);

  Future<void> clearCachedProfile(String userId);
}
