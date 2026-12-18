import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/config/app_environment.dart';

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
}
