import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Opt-in earned achievement badge or custom reward record stored in
/// `achievements` (`achievement_key` unique per user) and synced across devices (§9.11).
@immutable
class AchievementEntity {
  const AchievementEntity({
    required this.id,
    required this.userId,
    required this.achievementKey,
    required this.earnedAt,
    this.metadata = const {},
    this.syncedAt,
  });

  final String id;
  final String userId;
  final String achievementKey;
  final DateTime earnedAt;
  final Map<String, dynamic> metadata;
  final DateTime? syncedAt;

  bool get isCustomReward => achievementKey.startsWith('custom_reward:');
  bool get isArchived => metadata['archived'] == true;
  bool get isClaimed => metadata['claimed_at'] != null;

  static Map<String, dynamic> parseMetadataJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const {};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      return const {};
    } catch (_) {
      return const {};
    }
  }

  String get metadataJson => jsonEncode(metadata);

  AchievementEntity copyWith({
    DateTime? earnedAt,
    Map<String, dynamic>? metadata,
    DateTime? syncedAt,
  }) {
    return AchievementEntity(
      id: id,
      userId: userId,
      achievementKey: achievementKey,
      earnedAt: earnedAt ?? this.earnedAt,
      metadata: metadata ?? this.metadata,
      syncedAt: syncedAt ?? this.syncedAt,
    );
  }

  Map<String, dynamic> toPayloadJson() => {
    'id': id,
    'user_id': userId,
    'achievement_key': achievementKey,
    'earned_at': earnedAt.toUtc().toIso8601String(),
    'metadata': metadata,
    'created_at': earnedAt.toUtc().toIso8601String(),
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  };
}
