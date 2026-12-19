import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/app/app.dart';
import 'package:habitflow/app/providers/app_providers.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/theme/theme_mode_provider.dart';
import 'package:habitflow/data/local/database/app_database.dart';
import 'package:habitflow/data/local/providers/local_database_providers.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:habitflow/features/authentication/domain/entities/auth_user.dart';
import 'package:habitflow/features/authentication/presentation/controllers/auth_controller.dart';
import 'package:habitflow/features/profile/presentation/controllers/profile_controller.dart';
import 'package:habitflow/services/image/avatar_picker_service.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_auth_and_profile.dart';
import '../helpers/pump_app_helpers.dart';

Widget _buildAuthApp({
  required AppDatabase db,
  required FakeAuthRepository authRepo,
  required FakeProfileRepository profileRepo,
  FakeAvatarPickerService? avatarPicker,
}) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      themePreferenceStoreProvider.overrideWithValue(
        InMemoryThemeStore(ThemeMode.light),
      ),
      appEnvironmentProvider.overrideWithValue(
        const AppEnvironment(
          flavor: AppFlavor.development,
          supabaseUrl: 'https://habitflow-demo.supabase.co',
          supabasePublishableKey: 'sb_publishable_public_only',
        ),
      ),
      supabaseBootstrapStateProvider.overrideWithValue(
        const SupabaseBootstrapState(phase: SupabaseInitPhase.initialized),
      ),
      authRepositoryProvider.overrideWithValue(authRepo),
      profileRepositoryProvider.overrideWithValue(profileRepo),
      if (avatarPicker != null)
        avatarPickerServiceProvider.overrideWithValue(avatarPicker),
    ],
    child: const HabitFlowApp(),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'Unauthenticated user routes to login and signing in opens Overview',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final authRepo = FakeAuthRepository();
      final profileRepo = FakeProfileRepository();
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        _buildAuthApp(db: db, authRepo: authRepo, profileRepo: profileRepo),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in to HabitFlow'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'alex@habitflow.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'StrongPass123',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();

      expect(find.text('Welcome, Alex Morgan'), findsOneWidget);
      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets(
    'Registration requiring verification opens Verify Email and resends link',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final authRepo = FakeAuthRepository()..requireVerificationOnSignUp = true;
      final profileRepo = FakeProfileRepository();
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        _buildAuthApp(db: db, authRepo: authRepo, profileRepo: profileRepo),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      expect(find.text('Create your account'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Display name (optional)'),
        'Alex Morgan',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'newuser@habitflow.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'StrongPass123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'StrongPass123',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
      await tester.pumpAndSettle();

      expect(find.text('Verify your email'), findsOneWidget);

      await tester.tap(find.text('Resend Verification Email'));
      await tester.pumpAndSettle();
      expect(authRepo.resendCount, 1);
      expect(find.textContaining('Verification email re-sent'), findsOneWidget);

      await cleanupWidgetTestDb(tester, db);
    },
  );

  testWidgets('Forgot password screen sends reset email', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final authRepo = FakeAuthRepository();
    final profileRepo = FakeProfileRepository();
    addTearDown(authRepo.dispose);

    await tester.pumpWidget(
      _buildAuthApp(db: db, authRepo: authRepo, profileRepo: profileRepo),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Reset your password'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'alex@habitflow.test',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Send Reset Link'));
    await tester.pumpAndSettle();

    expect(authRepo.resetEmailCount, 1);
    expect(find.text('Reset link sent'), findsOneWidget);

    await cleanupWidgetTestDb(tester, db);
  });

  testWidgets(
    'Profile editor updates display name, uploads/removes avatar, and signs out',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final authRepo = FakeAuthRepository(
        initialState: const AuthState.authenticated(
          AuthUser(
            id: 'user-1',
            email: 'alex@habitflow.test',
            isEmailVerified: true,
            displayNameHint: 'Alex Morgan',
          ),
        ),
      );
      final profileRepo = FakeProfileRepository();
      final picker = FakeAvatarPickerService(
        nextImage: PickedAvatarImage(
          bytes: Uint8List.fromList([1, 2, 3, 4]),
          extension: 'png',
        ),
      );
      addTearDown(authRepo.dispose);

      await tester.pumpWidget(
        _buildAuthApp(
          db: db,
          authRepo: authRepo,
          profileRepo: profileRepo,
          avatarPicker: picker,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Edit Profile & Avatar'));
      await tester.pumpAndSettle();

      expect(find.text('Profile & Avatar'), findsOneWidget);
      expect(find.text('Cloud Profile Synced'), findsOneWidget);

      // Update display name.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Display name'),
        'Alex Updated',
      );
      await tester.tap(find.text('Save Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Alex Updated'), findsWidgets);

      // Upload and remove avatar.
      await tester.tap(find.text('Upload Photo'));
      await tester.pumpAndSettle();
      expect(find.text('Change Photo'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);

      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Upload Photo'), findsOneWidget);

      // Sign out with confirmation dialog.
      await tester.ensureVisible(find.text('Sign Out'));
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign out of HabitFlow?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Sign Out'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to HabitFlow'), findsOneWidget);

      await cleanupWidgetTestDb(tester, db);
    },
  );
}
