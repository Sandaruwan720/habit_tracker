import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:habitflow/core/diagnostics/app_diagnostics_service.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/data/sync/sync_scheduler.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/services/background/background_sync_service.dart';
import 'package:habitflow/services/notifications/notification_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Server boundary invoking the trusted `delete-account` Supabase Edge Function
/// so service-role credentials stay strictly server-side (§9.12, §12).
abstract interface class RemoteAccountDeletionClient {
  Future<void> deleteRemoteAccount();
}

class SupabaseAccountDeletionClient implements RemoteAccountDeletionClient {
  SupabaseAccountDeletionClient(this._client);

  final SupabaseClient _client;

  @override
  Future<void> deleteRemoteAccount() async {
    try {
      final response = await _client.functions.invoke(
        'delete-account',
        method: HttpMethod.post,
      );
      if (response.status >= 400) {
        final message = response.data is Map
            ? ((response.data as Map)['error']?.toString() ??
                  'Cloud account deletion failed.')
            : 'Cloud account deletion failed (HTTP ${response.status}).';
        throw SyncFailure(
          userMessage: message,
          debugCode: 'ACCOUNT_DELETE_HTTP_${response.status}',
        );
      }
    } on AppFailure {
      rethrow;
    } on FunctionException catch (error) {
      if (error.status == 404) {
        throw const ConfigurationFailure(
          userMessage: 'Account deletion Edge Function (`delete-account`) is not deployed yet on Supabase.',
          debugCode: 'ACCOUNT_DELETE_FUNCTION_MISSING',
        );
      }
      throw SyncFailure(
        userMessage: 'Could not complete cloud account deletion. Check your connection and try again.',
        debugCode: 'ACCOUNT_DELETE_FUNC_${error.status}',
        cause: error,
      );
    } catch (error) {
      throw SupabaseClientService.mapError(error);
    }
  }
}

class UnconfiguredAccountDeletionClient implements RemoteAccountDeletionClient {
  @override
  Future<void> deleteRemoteAccount() async {
    throw const ConfigurationFailure(
      userMessage: 'Supabase client is not configured; cloud account deletion requires a connected cloud session.',
      debugCode: 'ACCOUNT_DELETE_UNCONFIGURED',
    );
  }
}

final remoteAccountDeletionClientProvider =
    Provider<RemoteAccountDeletionClient>((ref) {
      final client = ref.watch(supabaseClientProvider);
      if (client == null) {
        return UnconfiguredAccountDeletionClient();
      }
      return SupabaseAccountDeletionClient(client);
    });

/// Coordinates permanent cloud + local account deletion (§9.12).
class AccountDeletionController extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<bool> deleteCurrentAccount() async {
    final userId = ref.read(activeUserIdProvider);
    if (userId == null) {
      state = AsyncError(
        const AuthenticationFailure(
          userMessage: 'Sign in before deleting an account.',
          debugCode: 'ACCOUNT_DELETE_NO_SESSION',
        ),
        StackTrace.current,
      );
      return false;
    }

    state = const AsyncLoading();
    final result = await AsyncValue.guard(() async {
      await ref.read(remoteAccountDeletionClientProvider).deleteRemoteAccount();
      await ref.read(backgroundSyncServiceProvider).cancelScheduledSync();
      try {
        await ref.read(notificationGatewayProvider).cancelAll();
      } catch (e, stack) {
        ref
            .read(appDiagnosticsServiceProvider)
            .recordError('account_deletion_notifications', e, stack);
      }

      await ref
          .read(outboxLocalRepositoryProvider)
          .clearAccountLocalData(userId, allowWithPendingOutbox: true);
      await ref.read(localProfileCacheProvider).clear(userId);
      await ref.read(authRepositoryProvider).signOut();

      ref
          .read(appDiagnosticsServiceProvider)
          .recordInfo(
            'account_deletion',
            'Completed permanent account cleanup.',
          );
    });

    if (result.hasError) {
      ref
          .read(appDiagnosticsServiceProvider)
          .recordError('account_deletion', result.error!, result.stackTrace);
    }
    state = result;
    return !result.hasError;
  }

  String? get errorMessage {
    final err = state.error;
    if (err == null) {
      return null;
    }
    if (err is AppFailure) {
      return err.userMessage;
    }
    return 'Unable to delete account right now.';
  }
}

final accountDeletionControllerProvider =
    NotifierProvider<AccountDeletionController, AsyncValue<void>>(
      AccountDeletionController.new,
    );
