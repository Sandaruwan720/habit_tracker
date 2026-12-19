import 'package:flutter_test/flutter_test.dart';
import 'package:habitflow/core/config/app_environment.dart';
import 'package:habitflow/core/config/app_environment_loader.dart';
import 'package:habitflow/data/remote/supabase_client_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('SupabaseClientService initializes cleanly when configured via dart-define or local .env', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});

    final defined = AppEnvironment.fromDartDefines();
    final env = defined.validate().isConfigured
        ? defined
        : AppEnvironmentLoader.load();

    final result = await SupabaseClientService.initializeIfConfigured(env);

    if (env.validate().isConfigured) {
      expect(result.phase, SupabaseInitPhase.initialized);
      expect(result.isReady, isTrue);
      expect(Supabase.instance.client.auth.currentSession, isNull);
    } else {
      expect(result.phase, SupabaseInitPhase.unconfigured);
      expect(result.isReady, isFalse);
    }
  });
}
