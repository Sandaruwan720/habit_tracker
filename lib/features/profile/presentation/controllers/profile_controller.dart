import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/data/datasources/local_profile_cache.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:habitflow/features/profile/domain/repositories/profile_repository.dart';
import 'package:habitflow/services/image/avatar_picker_service.dart';

/// Overridden during bootstrap with [SharedPreferencesProfileCache].
final localProfileCacheProvider = Provider<LocalProfileCache>((ref) {
  return InMemoryProfileCache();
});

/// Overridden during bootstrap when Supabase is configured.
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  throw UnimplementedError('profileRepositoryProvider must be overridden');
});

/// Platform avatar picker abstraction (overridable in widget/unit tests).
final avatarPickerServiceProvider = Provider<AvatarPickerService>((ref) {
  return ImagePickerAvatarService();
});

@immutable
class ProfileViewState {
  const ProfileViewState({
    this.profile,
    this.avatarUrl,
    this.isOfflineCache = false,
    this.isSaving = false,
    this.actionError,
  });

  final UserProfile? profile;
  final String? avatarUrl;
  final bool isOfflineCache;
  final bool isSaving;
  final String? actionError;

  ProfileViewState copyWith({
    UserProfile? profile,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    bool? isOfflineCache,
    bool? isSaving,
    String? actionError,
    bool clearActionError = false,
  }) {
    return ProfileViewState(
      profile: profile ?? this.profile,
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      isOfflineCache: isOfflineCache ?? this.isOfflineCache,
      isSaving: isSaving ?? this.isSaving,
      actionError: clearActionError ? null : (actionError ?? this.actionError),
    );
  }
}

/// Manages the signed-in user's [UserProfile], signed avatar URL, and mutations.
class ProfileController extends AsyncNotifier<ProfileViewState> {
  @override
  Future<ProfileViewState> build() async {
    final authState = ref.watch(currentAuthStateProvider);
    final user = authState.user;
    if (!authState.isAuthenticated || user == null) {
      return const ProfileViewState();
    }

    final repository = ref.watch(profileRepositoryProvider);
    final loaded = await repository.loadProfile(
      userId: user.id,
      fallbackDisplayName: user.displayNameHint,
      fallbackEmail: user.email,
    );

    String? signedUrl;
    final avatarPath = loaded.profile.avatarPath;
    if (!loaded.isFromCache && avatarPath != null && avatarPath.isNotEmpty) {
      signedUrl = await repository.getSignedAvatarUrl(avatarPath);
    }

    return ProfileViewState(
      profile: loaded.profile,
      avatarUrl: signedUrl,
      isOfflineCache: loaded.isFromCache,
    );
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  Future<bool> saveProfile({
    required String displayName,
    required String timezone,
    required String locale,
    required int weekStartsOn,
  }) async {
    final current = state.asData?.value;
    final profile = current?.profile;
    if (current == null || profile == null) {
      return false;
    }

    state = AsyncData(current.copyWith(isSaving: true, clearActionError: true));
    try {
      final updated = await ref
          .read(profileRepositoryProvider)
          .updateProfile(
            profile.copyWith(
              displayName: displayName,
              timezone: timezone,
              locale: locale,
              weekStartsOn: weekStartsOn,
            ),
          );
      state = AsyncData(
        current.copyWith(
          profile: updated,
          isOfflineCache: false,
          isSaving: false,
          clearActionError: true,
        ),
      );
      return true;
    } catch (error) {
      state = AsyncData(
        current.copyWith(isSaving: false, actionError: _mapMessage(error)),
      );
      return false;
    }
  }

  Future<bool> pickAndUploadAvatar() async {
    final current = state.asData?.value;
    final profile = current?.profile;
    if (current == null || profile == null) {
      return false;
    }

    try {
      final picked = await ref
          .read(avatarPickerServiceProvider)
          .pickFromGallery();
      if (picked == null) {
        return false;
      }

      state = AsyncData(
        current.copyWith(isSaving: true, clearActionError: true),
      );
      final repository = ref.read(profileRepositoryProvider);
      final updated = await repository.uploadAvatar(
        profile: profile,
        bytes: picked.bytes,
        fileExtension: picked.extension,
      );
      final signedUrl = updated.avatarPath != null
          ? await repository.getSignedAvatarUrl(updated.avatarPath!)
          : null;

      state = AsyncData(
        current.copyWith(
          profile: updated,
          avatarUrl: signedUrl,
          clearAvatarUrl: signedUrl == null,
          isOfflineCache: false,
          isSaving: false,
          clearActionError: true,
        ),
      );
      return true;
    } catch (error) {
      state = AsyncData(
        current.copyWith(isSaving: false, actionError: _mapMessage(error)),
      );
      return false;
    }
  }

  Future<bool> removeAvatar() async {
    final current = state.asData?.value;
    final profile = current?.profile;
    if (current == null || profile == null) {
      return false;
    }

    state = AsyncData(current.copyWith(isSaving: true, clearActionError: true));
    try {
      final updated = await ref
          .read(profileRepositoryProvider)
          .removeAvatar(profile);
      state = AsyncData(
        current.copyWith(
          profile: updated,
          clearAvatarUrl: true,
          isOfflineCache: false,
          isSaving: false,
          clearActionError: true,
        ),
      );
      return true;
    } catch (error) {
      state = AsyncData(
        current.copyWith(isSaving: false, actionError: _mapMessage(error)),
      );
      return false;
    }
  }

  static String _mapMessage(Object error) {
    if (error is AppFailure) {
      return error.userMessage;
    }
    return 'Unable to update profile right now.';
  }
}

final profileControllerProvider =
    AsyncNotifierProvider<ProfileController, ProfileViewState>(
      ProfileController.new,
    );
