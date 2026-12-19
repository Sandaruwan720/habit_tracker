import 'package:flutter/foundation.dart';

/// User profile matching the `public.profiles` Supabase schema (§11.2).
@immutable
class UserProfile {
  const UserProfile({
    required this.id,
    required this.displayName,
    this.avatarPath,
    this.timezone = 'UTC',
    this.locale = 'en',
    this.weekStartsOn = DateTime.monday,
    required this.createdAt,
    required this.updatedAt,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now().toUtc();
    return UserProfile(
      id: (json['id'] ?? '').toString(),
      displayName: (json['display_name'] ?? '').toString(),
      avatarPath: json['avatar_path']?.toString(),
      timezone: (json['timezone'] as String?)?.trim().isNotEmpty == true
          ? json['timezone'].toString()
          : 'UTC',
      locale: (json['locale'] as String?)?.trim().isNotEmpty == true
          ? json['locale'].toString()
          : 'en',
      weekStartsOn: _parseWeekStart(json['week_starts_on']),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString())?.toUtc() ??
          now,
      updatedAt:
          DateTime.tryParse((json['updated_at'] ?? '').toString())?.toUtc() ??
          now,
    );
  }

  final String id;
  final String displayName;
  final String? avatarPath;
  final String timezone;
  final String locale;
  final int weekStartsOn;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get effectiveDisplayName =>
      displayName.trim().isNotEmpty ? displayName.trim() : 'HabitFlow User';

  String get initials {
    final parts = effectiveDisplayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'HF';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  UserProfile copyWith({
    String? displayName,
    String? avatarPath,
    bool clearAvatarPath = false,
    String? timezone,
    String? locale,
    int? weekStartsOn,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      id: id,
      displayName: displayName ?? this.displayName,
      avatarPath: clearAvatarPath ? null : (avatarPath ?? this.avatarPath),
      timezone: timezone ?? this.timezone,
      locale: locale ?? this.locale,
      weekStartsOn: weekStartsOn ?? this.weekStartsOn,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'display_name': displayName,
      'avatar_path': avatarPath,
      'timezone': timezone,
      'locale': locale,
      'week_starts_on': weekStartsOn,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  static int _parseWeekStart(Object? value) {
    final parsed = value is int ? value : int.tryParse(value?.toString() ?? '');
    if (parsed == null || parsed < 1 || parsed > 7) {
      return DateTime.monday;
    }
    return parsed;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is UserProfile &&
            other.id == id &&
            other.displayName == displayName &&
            other.avatarPath == avatarPath &&
            other.timezone == timezone &&
            other.locale == locale &&
            other.weekStartsOn == weekStartsOn &&
            other.updatedAt == updatedAt);
  }

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    avatarPath,
    timezone,
    locale,
    weekStartsOn,
    updatedAt,
  );
}

/// Result of loading a profile, indicating whether data came live from Supabase
/// or from the user's offline local cache.
@immutable
class ProfileLoadResult {
  const ProfileLoadResult({required this.profile, required this.isFromCache});

  final UserProfile profile;
  final bool isFromCache;
}

/// Common IANA timezones and supported locale/weekday options for profile UI.
abstract final class ProfileOptions {
  static const List<String> commonTimezones = [
    'UTC',
    'Asia/Colombo',
    'Asia/Kolkata',
    'Asia/Singapore',
    'Asia/Tokyo',
    'Europe/London',
    'Europe/Berlin',
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Los_Angeles',
    'Australia/Sydney',
  ];

  static const Map<String, String> locales = {
    'en': 'English',
    'si': 'සිංහල (Sinhala)',
    'ta': 'தமிழ் (Tamil)',
    'es': 'Español',
    'fr': 'Français',
    'de': 'Deutsch',
    'ja': '日本語',
  };

  static const Map<int, String> weekdays = {
    DateTime.monday: 'Monday',
    DateTime.tuesday: 'Tuesday',
    DateTime.wednesday: 'Wednesday',
    DateTime.thursday: 'Thursday',
    DateTime.friday: 'Friday',
    DateTime.saturday: 'Saturday',
    DateTime.sunday: 'Sunday',
  };
}
