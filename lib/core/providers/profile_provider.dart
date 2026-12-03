import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/profile/data/datasources/profile_local_datasource.dart';
import '../../features/profile/data/models/user_profile_model.dart';
import '../../features/profile/data/services/avatar_image_service.dart';
import '../../features/profile/domain/entities/user_profile_entity.dart';

/// Offline-first state provider for user profile and persistent local avatar.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider({
    ProfileLocalDatasource? local,
    AvatarImageService? avatarService,
    Future<void> Function()? onSync,
    Future<void> Function()? onLocalSaveSuccess,
    void Function(Object error)? onLocalSaveError,
    String? Function()? userIdProvider,
    String? Function()? emailProvider,
    DateTime? Function()? accountCreatedAtProvider,
    String? Function()? authDisplayNameProvider,
    Stream<String>? remoteSyncStream,
  })  : _local = local ?? ProfileLocalDatasource(),
        _avatarService = avatarService ?? AvatarImageService(),
        _onSync = onSync,
        _onLocalSaveSuccess = onLocalSaveSuccess,
        _onLocalSaveError = onLocalSaveError,
        _userIdProvider = userIdProvider,
        _emailProvider = emailProvider,
        _accountCreatedAtProvider = accountCreatedAtProvider,
        _authDisplayNameProvider = authDisplayNameProvider {
    if (remoteSyncStream != null) {
      _remoteSub = remoteSyncStream.listen((syncedUserId) {
        if (_currentUserId == syncedUserId) {
          refreshFromLocal();
        }
      });
    }
  }

  final ProfileLocalDatasource _local;
  final AvatarImageService _avatarService;
  final Future<void> Function()? _onSync;
  final Future<void> Function()? _onLocalSaveSuccess;
  final void Function(Object error)? _onLocalSaveError;
  final String? Function()? _userIdProvider;
  final String? Function()? _emailProvider;
  final DateTime? Function()? _accountCreatedAtProvider;
  final String? Function()? _authDisplayNameProvider;

  StreamSubscription<String>? _remoteSub;
  UserProfileEntity? _profile;
  bool _isLoading = false;
  bool _isSaving = false;

  UserProfileEntity? get profile => _profile;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;

  String? get _currentUserId {
    if (_userIdProvider != null) return _userIdProvider();
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String get _currentEmail {
    if (_emailProvider != null) return _emailProvider() ?? '';
    try {
      return Supabase.instance.client.auth.currentUser?.email ?? '';
    } catch (_) {
      return '';
    }
  }

  DateTime? get _accountCreatedAt {
    if (_accountCreatedAtProvider != null) return _accountCreatedAtProvider();
    try {
      final raw = Supabase.instance.client.auth.currentUser?.createdAt;
      return raw != null ? DateTime.tryParse(raw) : null;
    } catch (_) {
      return null;
    }
  }

  String? get _authDisplayName {
    if (_authDisplayNameProvider != null) return _authDisplayNameProvider();
    try {
      return Supabase.instance.client.auth.currentUser?.userMetadata?['full_name']
          as String?;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    super.dispose();
  }

  Future<void> loadProfile() async {
    final userId = _currentUserId;
    if (userId == null) return;
    _isLoading = true;
    notifyListeners();
    try {
      var local = await _local.getProfile(userId);
      final email = _currentEmail;
      final accountCreated = _accountCreatedAt;
      if (local == null) {
        final now = DateTime.now().toUtc();
        local = UserProfileModel(
          userId: userId,
          email: email,
          fullName: _authDisplayName,
          displayName: _authDisplayName,
          accountCreatedAt: accountCreated,
          createdAt: now,
          updatedAt: now,
          syncPending: false,
        );
        await _local.upsertProfile(local, enqueueOutbox: false);
      } else if ((email.isNotEmpty && local.email != email) ||
          (accountCreated != null && local.accountCreatedAt == null)) {
        local = UserProfileModel.fromEntity(
          local.copyWith(
            email: email.isNotEmpty ? email : local.email,
            accountCreatedAt: accountCreated ?? local.accountCreatedAt,
          ),
        );
        await _local.upsertProfile(local, enqueueOutbox: false);
      }
      _profile = local;
    } catch (e) {
      debugPrint('[ProfileProvider] Local profile load failed: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshFromLocal() async {
    final userId = _currentUserId;
    if (userId == null) return;
    try {
      final local = await _local.getProfile(userId);
      if (local != null) {
        _profile = local;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<UserProfileEntity> updateProfile(UserProfileEntity updated) async {
    final userId = _currentUserId;
    if (userId == null) throw StateError('Not authenticated');
    _isSaving = true;
    notifyListeners();
    try {
      final latest = await _local.getProfile(userId) ?? _profile;
      final nextVersion = (latest?.version ?? updated.version) + 1;
      final saved = UserProfileModel.fromEntity(
        updated.copyWith(
          email: _currentEmail.isNotEmpty ? _currentEmail : updated.email,
          avatarPath: latest?.avatarPath ?? updated.avatarPath,
          avatarUploadStatus:
              latest?.avatarUploadStatus ?? updated.avatarUploadStatus,
          previousRemoteAvatarPath:
              latest?.previousRemoteAvatarPath ?? updated.previousRemoteAvatarPath,
          updatedAt: DateTime.now().toUtc(),
          syncPending: true,
          version: nextVersion,
        ),
      );
      await _local.upsertProfile(saved, enqueueOutbox: true);
      _profile = saved;
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
      return saved;
    } catch (e) {
      _onLocalSaveError?.call(e);
      rethrow;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Saves cropped/compressed PNG avatar bytes persistently to device & queues upload.
  Future<UserProfileEntity> saveAvatarBytes(Uint8List pngBytes) async {
    final userId = _currentUserId;
    if (userId == null) throw StateError('Not authenticated');
    _isSaving = true;
    notifyListeners();
    try {
      final current = await _local.getProfile(userId) ??
          _profile ??
          UserProfileEntity(
            userId: userId,
            email: _currentEmail,
            createdAt: DateTime.now().toUtc(),
            updatedAt: DateTime.now().toUtc(),
          );
      final persisted = await _avatarService.persistAvatarBytes(
        userId: userId,
        pngBytes: pngBytes,
        previousLocalPath: current.localAvatarPath,
      );
      final now = DateTime.now().toUtc();
      final saved = UserProfileModel.fromEntity(
        current.copyWith(
          localAvatarPath: persisted.localPath,
          localAvatarBytesBase64: persisted.base64Bytes,
          avatarUploadStatus: 'pending_upload',
          avatarUpdatedAt: now,
          previousRemoteAvatarPath:
              current.previousRemoteAvatarPath ?? current.avatarPath,
          updatedAt: now,
          syncPending: true,
          version: current.version + 1,
        ),
      );
      await _local.upsertProfile(saved, enqueueOutbox: true);
      _profile = saved;
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
      return saved;
    } catch (e) {
      _onLocalSaveError?.call(e);
      rethrow;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Removes the profile picture locally and queues remote deletion on next sync.
  Future<UserProfileEntity> removeAvatar() async {
    final userId = _currentUserId;
    if (userId == null) throw StateError('Not authenticated');
    _isSaving = true;
    notifyListeners();
    try {
      final current = await _local.getProfile(userId) ?? _profile;
      if (current == null) throw StateError('Profile not initialized');
      await _avatarService.deleteLocalAvatarFile(current.localAvatarPath);
      final remoteToDelete =
          current.previousRemoteAvatarPath ?? current.avatarPath;
      final now = DateTime.now().toUtc();
      final saved = UserProfileModel.fromEntity(
        current.copyWith(
          clearAvatarPath: true,
          clearLocalAvatarPath: true,
          clearLocalAvatarBytes: true,
          avatarUploadStatus:
              (remoteToDelete != null && remoteToDelete.isNotEmpty)
                  ? 'pending_remove'
                  : 'none',
          previousRemoteAvatarPath: remoteToDelete,
          avatarUpdatedAt: now,
          updatedAt: now,
          syncPending: true,
          version: current.version + 1,
        ),
      );
      await _local.upsertProfile(saved, enqueueOutbox: true);
      _profile = saved;
      notifyListeners();
      _notifyLocalSaveSuccess();
      _syncSilently();
      return saved;
    } catch (e) {
      _onLocalSaveError?.call(e);
      rethrow;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  void _notifyLocalSaveSuccess() {
    final cb = _onLocalSaveSuccess;
    if (cb == null) return;
    unawaited(cb().catchError((_) {}));
  }

  void _syncSilently() {
    final cb = _onSync;
    if (cb == null) return;
    unawaited(cb().catchError((_) {}));
  }

  /// Clears in-memory profile state on sign out without removing persisted local DB rows.
  void clear() {
    _profile = null;
    _isLoading = false;
    _isSaving = false;
    notifyListeners();
  }
}
