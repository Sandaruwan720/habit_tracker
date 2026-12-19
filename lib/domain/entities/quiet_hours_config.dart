import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Quiet hours schedule persisted inside `user_preferences.quiet_hours` (§9.10).
@immutable
class QuietHoursConfig {
  const QuietHoursConfig({
    this.enabled = false,
    this.startTime = '22:00',
    this.endTime = '07:00',
  });

  factory QuietHoursConfig.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const QuietHoursConfig();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const QuietHoursConfig();
      }
      final map = Map<String, dynamic>.from(decoded);
      return QuietHoursConfig(
        enabled: map['enabled'] == true,
        startTime: _normalizeTime((map['start_time'] ?? '22:00').toString()),
        endTime: _normalizeTime((map['end_time'] ?? '07:00').toString()),
      );
    } catch (_) {
      return const QuietHoursConfig();
    }
  }

  final bool enabled;
  final String startTime;
  final String endTime;

  static final RegExp _hhmmPattern = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

  static String _normalizeTime(String raw) {
    final trimmed = raw.trim();
    if (_hhmmPattern.hasMatch(trimmed)) {
      return trimmed;
    }
    return '22:00';
  }

  static ({int hour, int minute}) parseTime(
    String hhmm, {
    int fallbackHour = 9,
    int fallbackMinute = 0,
  }) {
    final match = _hhmmPattern.firstMatch(hhmm.trim());
    if (match == null) {
      return (hour: fallbackHour, minute: fallbackMinute);
    }
    return (
      hour: int.parse(match.group(1)!),
      minute: int.parse(match.group(2)!),
    );
  }

  int get startMinutes {
    final parsed = parseTime(startTime, fallbackHour: 22);
    return parsed.hour * 60 + parsed.minute;
  }

  int get endMinutes {
    final parsed = parseTime(endTime, fallbackHour: 7);
    return parsed.hour * 60 + parsed.minute;
  }

  /// Returns whether `[hour, minute]` falls within the configured quiet window.
  /// Supports overnight windows such as `22:00` -> `07:00`.
  bool containsHourMinute(int hour, int minute) {
    if (!enabled) {
      return false;
    }
    final target = hour * 60 + minute;
    final start = startMinutes;
    final end = endMinutes;
    if (start == end) {
      return false;
    }
    if (start < end) {
      return target >= start && target < end;
    }
    return target >= start || target < end;
  }

  /// Adjusts [candidate] forward to the end of quiet hours if it falls inside
  /// the active quiet hours interval. Preserves timezone offset semantics of [candidate].
  DateTime deferOutOfQuietHours(DateTime candidate) {
    if (!containsHourMinute(candidate.hour, candidate.minute)) {
      return candidate;
    }
    final start = startMinutes;
    final end = endMinutes;
    final endParsed = parseTime(endTime, fallbackHour: 7);
    final candidateMinutes = candidate.hour * 60 + candidate.minute;

    var dayOffset = 0;
    if (start > end && candidateMinutes >= start) {
      dayOffset = 1;
    }
    return DateTime(
      candidate.year,
      candidate.month,
      candidate.day + dayOffset,
      endParsed.hour,
      endParsed.minute,
    );
  }

  QuietHoursConfig copyWith({
    bool? enabled,
    String? startTime,
    String? endTime,
  }) {
    return QuietHoursConfig(
      enabled: enabled ?? this.enabled,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'start_time': _normalizeTime(startTime),
    'end_time': _normalizeTime(endTime),
  };

  String toJsonString() => jsonEncode(toJson());
}
