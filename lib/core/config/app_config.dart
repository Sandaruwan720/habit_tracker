/// ─────────────────────────────────────────────────────────────────────────────
/// AppConfig — centralised configuration for the HabitFlow app.
///
/// ⚠️  Replace [supabaseUrl] and [supabaseAnonKey] with your real project
///     values from:  Supabase Dashboard → Settings → API
/// ─────────────────────────────────────────────────────────────────────────────
class AppConfig {
  AppConfig._();

  // ---------------------------------------------------------------------------
  // Supabase
  // ---------------------------------------------------------------------------

  /// Your Supabase project URL, e.g. https://xxxxxxxxxxxx.supabase.co
  static const String supabaseUrl = 'https://omhxptrgxkfrqpmbharb.supabase.co';

  /// Your Supabase anon/public key
  static const String supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im9taHhwdHJneGtmcnFwbWJoYXJiIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU1MDMxNjUsImV4cCI6MjExMTA3OTE2NX0.M9OojAvvxgo6RlgGl5l4GEAED-14i0cH_udv7vYarjc';

  // ---------------------------------------------------------------------------
  // Sync
  // ---------------------------------------------------------------------------

  /// How often the background sync timer fires when online
  static const Duration syncInterval = Duration(seconds: 60);

  /// SharedPreferences key storing the last successful sync cursor (ISO-8601)
  static const String syncCursorKey = 'habitflow_sync_cursor';

  // ---------------------------------------------------------------------------
  // Debug Administrative Test Account (used only in kDebugMode)
  // ---------------------------------------------------------------------------

  static const String adminTestEmail = 'admin@habitflow.app';
  static const String adminTestPassword = 'AdminTest@1234';
}
