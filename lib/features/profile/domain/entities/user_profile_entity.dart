/// Offline-first domain model for user profile and avatar sync metadata.
class UserProfileEntity {
  const UserProfileEntity({
    required this.userId,
    required this.email,
    this.fullName,
    this.displayName,
    this.username,
    this.bio,
    this.dateOfBirth,
    this.gender,
    this.phoneNumber,
    this.country,
    this.motivationStatement,
    this.avatarPath,
    this.localAvatarPath,
    this.localAvatarBytesBase64,
    this.avatarUploadStatus = 'none',
    this.avatarUpdatedAt,
    this.previousRemoteAvatarPath,
    this.isProfilePrivate = true,
    this.accountCreatedAt,
    required this.createdAt,
    required this.updatedAt,
    this.syncPending = false,
    this.version = 1,
  });

  final String userId;
  final String email;
  final String? fullName;
  final String? displayName;
  final String? username;
  final String? bio;
  final DateTime? dateOfBirth;
  final String? gender;
  final String? phoneNumber;
  final String? country;
  final String? motivationStatement;
  final String? avatarPath;
  final String? localAvatarPath;
  final String? localAvatarBytesBase64;

  /// `'none' | 'pending_upload' | 'pending_remove' | 'uploaded' | 'failed'`
  final String avatarUploadStatus;
  final DateTime? avatarUpdatedAt;
  final String? previousRemoteAvatarPath;
  final bool isProfilePrivate;
  final DateTime? accountCreatedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool syncPending;
  final int version;

  String get effectiveName {
    final full = fullName?.trim() ?? '';
    if (full.isNotEmpty) return full;
    final disp = displayName?.trim() ?? '';
    if (disp.isNotEmpty) return disp;
    if (email.contains('@')) {
      final prefix = email.split('@').first.trim();
      if (prefix.isNotEmpty) {
        return prefix[0].toUpperCase() + prefix.substring(1);
      }
    }
    return 'HabitFlow Member';
  }

  String get effectiveShortName {
    final disp = displayName?.trim() ?? '';
    if (disp.isNotEmpty) return disp;
    final full = fullName?.trim() ?? '';
    if (full.isNotEmpty) return full.split(' ').first;
    return effectiveName;
  }

  String get initials {
    final words = effectiveName
        .split(RegExp(r'\s+'))
        .where((w) => w.trim().isNotEmpty)
        .toList();
    if (words.isEmpty) return 'U';
    if (words.length == 1) return words.first[0].toUpperCase();
    return (words.first[0] + words.last[0]).toUpperCase();
  }

  bool get hasAvatar =>
      (localAvatarBytesBase64 != null &&
          localAvatarBytesBase64!.isNotEmpty) ||
      (localAvatarPath != null && localAvatarPath!.isNotEmpty) ||
      (avatarPath != null && avatarPath!.isNotEmpty);

  UserProfileEntity copyWith({
    String? email,
    String? fullName,
    bool clearFullName = false,
    String? displayName,
    bool clearDisplayName = false,
    String? username,
    bool clearUsername = false,
    String? bio,
    bool clearBio = false,
    DateTime? dateOfBirth,
    bool clearDateOfBirth = false,
    String? gender,
    bool clearGender = false,
    String? phoneNumber,
    bool clearPhoneNumber = false,
    String? country,
    bool clearCountry = false,
    String? motivationStatement,
    bool clearMotivationStatement = false,
    String? avatarPath,
    bool clearAvatarPath = false,
    String? localAvatarPath,
    bool clearLocalAvatarPath = false,
    String? localAvatarBytesBase64,
    bool clearLocalAvatarBytes = false,
    String? avatarUploadStatus,
    DateTime? avatarUpdatedAt,
    bool clearAvatarUpdatedAt = false,
    String? previousRemoteAvatarPath,
    bool clearPreviousRemoteAvatarPath = false,
    bool? isProfilePrivate,
    DateTime? accountCreatedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? syncPending,
    int? version,
  }) {
    return UserProfileEntity(
      userId: userId,
      email: email ?? this.email,
      fullName: clearFullName ? null : (fullName ?? this.fullName),
      displayName: clearDisplayName ? null : (displayName ?? this.displayName),
      username: clearUsername ? null : (username ?? this.username),
      bio: clearBio ? null : (bio ?? this.bio),
      dateOfBirth:
          clearDateOfBirth ? null : (dateOfBirth ?? this.dateOfBirth),
      gender: clearGender ? null : (gender ?? this.gender),
      phoneNumber:
          clearPhoneNumber ? null : (phoneNumber ?? this.phoneNumber),
      country: clearCountry ? null : (country ?? this.country),
      motivationStatement: clearMotivationStatement
          ? null
          : (motivationStatement ?? this.motivationStatement),
      avatarPath: clearAvatarPath ? null : (avatarPath ?? this.avatarPath),
      localAvatarPath: clearLocalAvatarPath
          ? null
          : (localAvatarPath ?? this.localAvatarPath),
      localAvatarBytesBase64: clearLocalAvatarBytes
          ? null
          : (localAvatarBytesBase64 ?? this.localAvatarBytesBase64),
      avatarUploadStatus: avatarUploadStatus ?? this.avatarUploadStatus,
      avatarUpdatedAt: clearAvatarUpdatedAt
          ? null
          : (avatarUpdatedAt ?? this.avatarUpdatedAt),
      previousRemoteAvatarPath: clearPreviousRemoteAvatarPath
          ? null
          : (previousRemoteAvatarPath ?? this.previousRemoteAvatarPath),
      isProfilePrivate: isProfilePrivate ?? this.isProfilePrivate,
      accountCreatedAt: accountCreatedAt ?? this.accountCreatedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncPending: syncPending ?? this.syncPending,
      version: version ?? this.version,
    );
  }
}
