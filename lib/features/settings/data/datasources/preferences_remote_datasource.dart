import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/user_preferences_model.dart';

class PreferencesRemoteDatasource {
  SupabaseClient get _client => Supabase.instance.client;
  static const Duration _requestTimeout = Duration(seconds: 15);

  Future<UserPreferencesModel?> fetchPreferences(String userId) async {
    final rows = await _client
        .from('user_preferences')
        .select()
        .eq('user_id', userId)
        .limit(1)
        .timeout(_requestTimeout);
    if ((rows as List).isEmpty) return null;
    return UserPreferencesModel.fromSupabase(
      Map<String, dynamic>.from(rows.first as Map),
    );
  }

  Future<void> upsertPreferences(UserPreferencesModel prefs) async {
    try {
      await _client
          .from('user_preferences')
          .upsert(
            prefs.toSupabaseMap(includeExtended: true),
            onConflict: 'user_id',
          )
          .timeout(_requestTimeout);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST204' || e.code == '42703') {
        await _client
            .from('user_preferences')
            .upsert(
              prefs.toSupabaseMap(includeExtended: false),
              onConflict: 'user_id',
            )
            .timeout(_requestTimeout);
        return;
      }
      rethrow;
    }
  }
}
