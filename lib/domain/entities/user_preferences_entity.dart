import 'package:flutter/foundation.dart';

/// User preferences persisted locally in Drift and synced with Supabase (§11.2).
@immutable
class UserPreferencesEntity {
  const UserPreferencesEntity({
    required this.id,
    required this.userId,
    this.theme = 'system',
    this.dateFormat = 'MMM d, y',
    this.timeFormat = '12h',
    this.notificationsEnabled = true,
    this.quietHoursJson,
    this.dailyReviewTime,
    this.gamificationEnabled = false,
    this.version = 1,
    required this.createdAt,
    required this.updatedAt,
    this.syncedAt,
  });

  final String id;
  final String userId;
  final String theme;
  final String dateFormat;
  final String timeFormat;
  final bool notificationsEnabled;
  final String? quietHoursJson;
  final String? dailyReviewTime;
  final bool gamificationEnabled;
  final int version;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? syncedAt;

  UserPreferencesEntity copyWith({
    String? theme,
    String? dateFormat,
    String? timeFormat,
    bool? notificationsEnabled,
    String? quietHoursJson,
    bool clearQuietHoursJson = false,
    String? dailyReviewTime,
    bool clearDailyReviewTime = false,
    bool? gamificationEnabled,
    int? version,
    DateTime? updatedAt,
    DateTime? syncedAt,
  }) {
    return UserPreferencesEntity(
      id: id,
      userId: userId,
      theme: theme ?? this.theme,
      dateFormat: dateFormat ?? this.dateFormat,
      timeFormat: timeFormat ?? this.timeFormat,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      quietHoursJson: clearQuietHoursJson
          ? null
          : (quietHoursJson ?? this.quietHoursJson),
      dailyReviewTime: clearDailyReviewTime
          ? null
          : (dailyReviewTime ?? this.dailyReviewTime),
      gamificationEnabled: gamificationEnabled ?? this.gamificationEnabled,
      version: version ?? this.version,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncedAt: syncedAt ?? this.syncedAt,
    );
  }

  Map<String, dynamic> toPayloadJson() => {
    'id': id,
    'user_id': userId,
    'theme': theme,
    'date_format': dateFormat,
    'time_format': timeFormat,
    'notifications_enabled': notificationsEnabled,
    'quiet_hours': quietHoursJson,
    'daily_review_time': dailyReviewTime,
    'gamification_enabled': gamificationEnabled,
    'version': version,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };
}
