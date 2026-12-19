import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/errors/app_failure.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/data/datasources/local_profile_cache.dart';
import 'package:habitflow/features/profile/domain/entities/user_profile.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../helpers/fake_auth_and_profile.dart';

void main() {
  group('Auth validation & AuthActionController', () {
    test('validates email and password rules', () {
      expect(AuthActionController.validateEmail(''), isNotNull);
      expect(AuthActionController.validateEmail('invalid-email'), isNotNull);
      expect(AuthActionController.validateEmail('alex@example.com'), isNull);

      expect(AuthActionController.validatePassword(''), isNotNull);
      expect(
        AuthActionController.validatePassword('short', requireStrong: true),
        isNotNull,
      );
      expect(
        AuthActionController.validatePassword(
          'StrongPass123',
          requireStrong: true,
        ),
        isNull,
      );
    });

    test('signOut clears cached profile for the signed-out user', () async {
      final fakeAuth = FakeAuthRepository(
        initialState: const AuthState.authenticated(
          AuthUser(
            id: 'user-1',
            email: 'alex@habitflow.test',
            isEmailVerified: true,
          ),
        ),
      );
      final fakeProfile = FakeProfileRepository();

      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(fakeAuth),
          profileRepositoryProvider.overrideWithValue(fakeProfile),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await fakeAuth.dispose();
      });

      final signedOut = await container
          .read(authActionControllerProvider.notifier)
          .signOut();

      expect(signedOut, isTrue);
      expect(fakeAuth.signOutCount, 1);
      expect(fakeProfile.clearedCount, 1);
      expect(fakeAuth.currentState.isAuthenticated, isFalse);
    });
  });

  group('SupabaseClientService.mapError', () {
    test('maps AuthException cases to typed failures', () {
      final unverified = SupabaseClientService.mapError(
        const sb.AuthException('Email not confirmed'),
      );
      expect(unverified, isA<AuthenticationFailure>());
      expect(unverified.debugCode, 'AUTH_EMAIL_NOT_VERIFIED');

      final badCreds = SupabaseClientService.mapError(
        const sb.AuthException('Invalid login credentials'),
      );
      expect(badCreds, isA<AuthenticationFailure>());
      expect(badCreds.debugCode, 'AUTH_INVALID_CREDENTIALS');
    });

    test('maps Postgrest, Storage, and network errors safely', () {
      final rls = SupabaseClientService.mapError(
        const sb.PostgrestException(
          message: 'permission denied',
          code: '42501',
        ),
      );
      expect(rls, isA<PermissionFailure>());

      final missingTable = SupabaseClientService.mapError(
        const sb.PostgrestException(
          message: 'missing schema cache',
          code: 'PGRST205',
        ),
      );
      expect(missingTable, isA<ConfigurationFailure>());

      final storageForbidden = SupabaseClientService.mapError(
        const sb.StorageException('denied', statusCode: '403'),
      );
      expect(storageForbidden, isA<PermissionFailure>());

      final offline = SupabaseClientService.mapError(
        const SocketException('Failed host lookup'),
      );
      expect(offline, isA<NetworkFailure>());

      final timedOut = SupabaseClientService.mapError(
        TimeoutException('Timed out'),
      );
      expect(timedOut, isA<NetworkFailure>());
    });
  });

  group('UserProfile & SharedPreferencesProfileCache account isolation', () {
    test('serializes profile fields and computes initials', () {
      final profile = UserProfile.fromJson({
        'id': 'u-42',
        'display_name': 'Tharuka Sandaruwan',
        'avatar_path': 'u-42/avatar.png',
        'timezone': 'Asia/Colombo',
        'locale': 'en',
        'week_starts_on': 7,
        'created_at': '2026-12-18T10:00:00Z',
        'updated_at': '2026-12-18T10:05:00Z',
      });

      expect(profile.initials, 'TS');
      expect(profile.weekStartsOn, DateTime.sunday);
      expect(profile.timezone, 'Asia/Colombo');

      final roundTrip = UserProfile.fromJson(profile.toJson());
      expect(roundTrip, profile);
    });

    test('isolates cached profiles strictly by userId', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = SharedPreferencesProfileCache(prefs);

      final userA = UserProfile(
        id: 'user-a',
        displayName: 'User Alpha',
        timezone: 'UTC',
        locale: 'en',
        weekStartsOn: DateTime.monday,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      final userB = UserProfile(
        id: 'user-b',
        displayName: 'User Beta',
        timezone: 'Asia/Colombo',
        locale: 'si',
        weekStartsOn: DateTime.sunday,
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      await cache.write(userA);
      await cache.write(userB);

      expect((await cache.read('user-a'))?.displayName, 'User Alpha');
      expect((await cache.read('user-b'))?.displayName, 'User Beta');
      expect(await cache.read('user-c'), isNull);

      await cache.clear('user-a');
      expect(await cache.read('user-a'), isNull);
      expect((await cache.read('user-b'))?.displayName, 'User Beta');
    });
  });
}
