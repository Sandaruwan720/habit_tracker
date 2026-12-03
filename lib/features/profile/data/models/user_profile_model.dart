import '../../domain/entities/user_profile_entity.dart';

class UserProfileModel extends UserProfileEntity {
  const UserProfileModel({
    required super.userId,
    required super.email,
    super.fullName,
    super.displayName,
    super.username,
    super.bio,
    super.dateOfBirth,
    super.gender,
    super.phoneNumber,
    super.country,
    super.motivationStatement,
    super.avatarPath,
    super.localAvatarPath,
    super.localAvatarBytesBase64,
    super.avatarUploadStatus,
    super.avatarUpdatedAt,
    super.previousRemoteAvatarPath,
    super.isProfilePrivate,
    super.accountCreatedAt,
    required super.createdAt,
    required super.updatedAt,
    super.syncPending,
    super.version,
  });

  factory UserProfileModel.fromEntity(UserProfileEntity e) => UserProfileModel(
        userId: e.userId,
        email: e.email,
        fullName: e.fullName,
        displayName: e.displayName,
        username: e.username,
        bio: e.bio,
        dateOfBirth: e.dateOfBirth,
        gender: e.gender,
        phoneNumber: e.phoneNumber,
        country: e.country,
        motivationStatement: e.motivationStatement,
        avatarPath: e.avatarPath,
        localAvatarPath: e.localAvatarPath,
        localAvatarBytesBase64: e.localAvatarBytesBase64,
        avatarUploadStatus: e.avatarUploadStatus,
        avatarUpdatedAt: e.avatarUpdatedAt,
        previousRemoteAvatarPath: e.previousRemoteAvatarPath,
        isProfilePrivate: e.isProfilePrivate,
        accountCreatedAt: e.accountCreatedAt,
        createdAt: e.createdAt,
        updatedAt: e.updatedAt,
        syncPending: e.syncPending,
        version: e.version,
      );

  factory UserProfileModel.fromDbMap(Map<String, Object?> map) {
    final dobStr = map['date_of_birth'] as String?;
    final avatarUpdatedStr = map['avatar_updated_at'] as String?;
    final accountCreatedStr = map['account_created_at'] as String?;
    return UserProfileModel(
      userId: map['user_id'] as String,
      email: (map['email'] as String?) ?? '',
      fullName: map['full_name'] as String?,
      displayName: map['display_name'] as String?,
      username: map['username'] as String?,
      bio: map['bio'] as String?,
      dateOfBirth:
          dobStr != null && dobStr.isNotEmpty ? DateTime.tryParse(dobStr) : null,
      gender: map['gender'] as String?,
      phoneNumber: map['phone_number'] as String?,
      country: map['country'] as String?,
      motivationStatement: map['motivation_statement'] as String?,
      avatarPath: map['avatar_path'] as String?,
      localAvatarPath: map['local_avatar_path'] as String?,
      localAvatarBytesBase64: map['local_avatar_bytes'] as String?,
      avatarUploadStatus: (map['avatar_upload_status'] as String?) ?? 'none',
      avatarUpdatedAt: avatarUpdatedStr != null && avatarUpdatedStr.isNotEmpty
          ? DateTime.tryParse(avatarUpdatedStr)
          : null,
      previousRemoteAvatarPath: map['previous_remote_avatar_path'] as String?,
      isProfilePrivate: ((map['is_profile_private'] as num?)?.toInt() ?? 1) == 1,
      accountCreatedAt:
          accountCreatedStr != null && accountCreatedStr.isNotEmpty
              ? DateTime.tryParse(accountCreatedStr)
              : null,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      syncPending: ((map['sync_pending'] as num?)?.toInt() ?? 0) == 1,
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }

  factory UserProfileModel.fromSupabase(
    Map<String, dynamic> map, {
    String email = '',
    DateTime? accountCreatedAt,
  }) {
    final dobStr = map['date_of_birth'] as String?;
    final avatarUpdatedStr = map['avatar_updated_at'] as String?;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    return UserProfileModel(
      userId: map['user_id'] as String,
      email: email,
      fullName: map['full_name'] as String?,
      displayName: map['display_name'] as String?,
      username: map['username'] as String?,
      bio: map['bio'] as String?,
      dateOfBirth:
          dobStr != null && dobStr.isNotEmpty ? DateTime.tryParse(dobStr) : null,
      gender: map['gender'] as String?,
      phoneNumber: map['phone_number'] as String?,
      country: map['country'] as String?,
      motivationStatement: map['motivation_statement'] as String?,
      avatarPath: map['avatar_path'] as String?,
      avatarUploadStatus:
          (map['avatar_path'] as String?)?.isNotEmpty == true ? 'uploaded' : 'none',
      avatarUpdatedAt: avatarUpdatedStr != null && avatarUpdatedStr.isNotEmpty
          ? DateTime.tryParse(avatarUpdatedStr)
          : null,
      isProfilePrivate: map['is_profile_private'] as bool? ?? true,
      accountCreatedAt: accountCreatedAt,
      createdAt: DateTime.parse((map['created_at'] as String?) ?? nowIso),
      updatedAt: DateTime.parse((map['updated_at'] as String?) ?? nowIso),
      syncPending: false,
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, Object?> toDbMap() => {
        'id': userId,
        'user_id': userId,
        'email': email,
        'full_name': fullName,
        'display_name': displayName,
        'username': username,
        'bio': bio,
        'date_of_birth': dateOfBirth != null
            ? '${dateOfBirth!.year.toString().padLeft(4, '0')}-${dateOfBirth!.month.toString().padLeft(2, '0')}-${dateOfBirth!.day.toString().padLeft(2, '0')}'
            : null,
        'gender': gender,
        'phone_number': phoneNumber,
        'country': country,
        'motivation_statement': motivationStatement,
        'avatar_path': avatarPath,
        'local_avatar_path': localAvatarPath,
        'local_avatar_bytes': localAvatarBytesBase64,
        'avatar_upload_status': avatarUploadStatus,
        'avatar_updated_at': avatarUpdatedAt?.toUtc().toIso8601String(),
        'previous_remote_avatar_path': previousRemoteAvatarPath,
        'is_profile_private': isProfilePrivate ? 1 : 0,
        'account_created_at': accountCreatedAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'is_deleted': 0,
        'sync_pending': syncPending ? 1 : 0,
        'version': version,
      };

  /// Column set compatible with `ConflictResolutionService` when merging remote profiles.
  Map<String, Object?> toMergeDbMap({
    String? preservedLocalAvatarPath,
    String? preservedLocalAvatarBytes,
    String? preservedEmail,
    DateTime? preservedAccountCreatedAt,
  }) {
    final map = toDbMap();
    map['local_avatar_path'] = preservedLocalAvatarPath ?? localAvatarPath;
    map['local_avatar_bytes'] = preservedLocalAvatarBytes ?? localAvatarBytesBase64;
    map['previous_remote_avatar_path'] = null;
    if ((preservedEmail ?? '').isNotEmpty) {
      map['email'] = preservedEmail;
    }
    if (preservedAccountCreatedAt != null) {
      map['account_created_at'] =
          preservedAccountCreatedAt.toUtc().toIso8601String();
    }
    map['sync_pending'] = 0;
    return map;
  }

  Map<String, dynamic> toSupabaseMap({bool includeExtended = true}) {
    final map = <String, dynamic>{
      'user_id': userId,
      'display_name': displayName ?? fullName,
      'avatar_path': avatarPath,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
    if (includeExtended) {
      map.addAll({
        'full_name': fullName,
        'username': username,
        'bio': bio,
        'date_of_birth': dateOfBirth != null
            ? '${dateOfBirth!.year.toString().padLeft(4, '0')}-${dateOfBirth!.month.toString().padLeft(2, '0')}-${dateOfBirth!.day.toString().padLeft(2, '0')}'
            : null,
        'gender': gender,
        'phone_number': phoneNumber,
        'country': country,
        'motivation_statement': motivationStatement,
        'avatar_updated_at': avatarUpdatedAt?.toUtc().toIso8601String(),
        'is_profile_private': isProfilePrivate,
        'version': version,
      });
    }
    return map;
  }
}
