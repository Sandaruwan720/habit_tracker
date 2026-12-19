import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/config/app_environment_loader.dart';
import 'package:path/path.dart' as p;

void main() {
  group('AppFlavor.parse', () {
    test('parses production aliases cleanly', () {
      expect(AppFlavor.parse('production'), AppFlavor.production);
      expect(AppFlavor.parse('PROD'), AppFlavor.production);
    });

    test('defaults unknown values to development', () {
      expect(AppFlavor.parse('development'), AppFlavor.development);
      expect(AppFlavor.parse('staging'), AppFlavor.development);
      expect(AppFlavor.parse(''), AppFlavor.development);
    });
  });

  group('AppEnvironment.validate', () {
    test('reports missing URL and key when empty', () {
      const env = AppEnvironment(
        flavor: AppFlavor.development,
        supabaseUrl: '',
        supabasePublishableKey: '',
      );

      final result = env.validate();
      expect(result.isConfigured, isFalse);
      expect(result.hasSecurityViolation, isFalse);
      expect(result.issues.length, 2);
      expect(env.safeHostLabel, 'Not configured');
    });

    test('accepts valid https Supabase URL and public key', () {
      const env = AppEnvironment(
        flavor: AppFlavor.production,
        supabaseUrl: 'https://exampleproject.supabase.co',
        supabasePublishableKey: 'sb_publishable_demo_public_token',
      );

      final result = env.validate();
      expect(result.isConfigured, isTrue);
      expect(result.hasSecurityViolation, isFalse);
      expect(result.issues, isEmpty);
      expect(env.safeHostLabel, 'https://exampleproject.supabase.co');
    });

    test('accepts local development http://127.0.0.1 URL', () {
      const env = AppEnvironment(
        flavor: AppFlavor.development,
        supabaseUrl: 'http://127.0.0.1:54321',
        supabasePublishableKey: 'public_anon_local_key',
      );

      final result = env.validate();
      expect(result.isConfigured, isTrue);
      expect(result.hasSecurityViolation, isFalse);
    });

    test('rejects malformed or insecure non-local URL', () {
      const env = AppEnvironment(
        flavor: AppFlavor.production,
        supabaseUrl: 'http://remote.example.com',
        supabasePublishableKey: 'sb_publishable_demo_public_token',
      );

      final result = env.validate();
      expect(result.isConfigured, isFalse);
      expect(result.hasSecurityViolation, isFalse);
    });

    test('blocks server secret or service_role keys in client config', () {
      const secretKeyEnv = AppEnvironment(
        flavor: AppFlavor.development,
        supabaseUrl: 'https://exampleproject.supabase.co',
        supabasePublishableKey: 'sb_secret_should_never_be_in_client',
      );
      const serviceRoleEnv = AppEnvironment(
        flavor: AppFlavor.development,
        supabaseUrl: 'https://exampleproject.supabase.co',
        supabasePublishableKey: 'my_service_role_key',
      );

      final secretResult = secretKeyEnv.validate();
      final roleResult = serviceRoleEnv.validate();
      expect(secretResult.isConfigured, isFalse);
      expect(secretResult.hasSecurityViolation, isTrue);
      expect(roleResult.isConfigured, isFalse);
      expect(roleResult.hasSecurityViolation, isTrue);
    });
  });

  group('AppEnvironmentLoader', () {
    test('parses dotenv content ignoring BOM, comments, and quotes', () {
      final parsed = AppEnvironmentLoader.parseEnvContent('''\uFEFF# Comment
APP_ENV=development
SUPABASE_URL="https://demo-project.supabase.co"
SUPABASE_PUBLISHABLE_KEY='sb_publishable_demo_token'
''');
      expect(parsed, isNotNull);
      expect(parsed!.flavor, AppFlavor.development);
      expect(parsed.supabaseUrl, 'https://demo-project.supabase.co');
      expect(parsed.supabasePublishableKey, 'sb_publishable_demo_token');
      expect(parsed.validate().isConfigured, isTrue);
    });

    test('loads .env.development from workspace root in debug mode', () async {
      final tempDir = await Directory.systemTemp.createTemp('habitflow_env_');
      addTearDown(() => tempDir.delete(recursive: true));

      final envFile = File(p.join(tempDir.path, '.env.development'));
      await envFile.writeAsString('''
APP_ENV=development
SUPABASE_URL=https://local-test.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_test_only
''');

      final nested = Directory(p.join(tempDir.path, 'build', 'windows'));
      await nested.create(recursive: true);

      final loaded = AppEnvironmentLoader.load(
        workingDirectoryPath: nested.path,
      );
      expect(loaded.validate().isConfigured, isTrue);
      expect(loaded.supabaseUrl, 'https://local-test.supabase.co');
    });
  });
}
