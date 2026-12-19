import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// DST-safe date-only (`YYYY-MM-DD`) and user-timezone calendar service (§9.4,
/// §9.7, §14 Rules 7–8).
abstract final class LocalDateService {
  static bool _initialized = false;

  static void ensureInitialized() {
    if (_initialized) {
      return;
    }
    tz_data.initializeTimeZones();
    _initialized = true;
  }

  /// Resolves a [tz.Location] safely, falling back to `UTC` if unknown.
  static tz.Location resolveLocation(String ianaTimezone) {
    ensureInitialized();
    final trimmed = ianaTimezone.trim();
    if (trimmed.isEmpty || trimmed.toUpperCase() == 'UTC') {
      return tz.UTC;
    }
    try {
      return tz.getLocation(trimmed);
    } catch (_) {
      return tz.UTC;
    }
  }

  /// Converts a UTC timestamp into a `YYYY-MM-DD` local calendar date inside
  /// [ianaTimezone], handling DST offsets accurately.
  static String localDateForUtc(DateTime utcInstant, String ianaTimezone) {
    final location = resolveLocation(ianaTimezone);
    final zoned = tz.TZDateTime.from(utcInstant.toUtc(), location);
    return _formatParts(zoned.year, zoned.month, zoned.day);
  }

  /// Returns today's `YYYY-MM-DD` calendar date in [ianaTimezone].
  static String todayLocalDate(String ianaTimezone, {DateTime? nowUtc}) {
    return localDateForUtc((nowUtc ?? DateTime.now()).toUtc(), ianaTimezone);
  }

  /// Parses a `YYYY-MM-DD` string into a pure UTC midnight [DateTime] for
  /// DST-proof integer day arithmetic.
  static DateTime parseDateOnly(String localDate) {
    final parts = localDate.split('-');
    if (parts.length != 3) {
      throw FormatException('Invalid YYYY-MM-DD date: $localDate');
    }
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static String formatDateOnly(DateTime date) =>
      _formatParts(date.year, date.month, date.day);

  /// Adds [days] to [localDate] using UTC calendar math (immune to 23h/25h DST days).
  static String addDays(String localDate, int days) {
    final d = parseDateOnly(localDate);
    return formatDateOnly(DateTime.utc(d.year, d.month, d.day + days));
  }

  /// Exact integer calendar days from [fromDate] to [toDate].
  static int daysBetween(String fromDate, String toDate) {
    final from = parseDateOnly(fromDate);
    final to = parseDateOnly(toDate);
    return to.difference(from).inDays;
  }

  /// ISO weekday (`1` Monday .. `7` Sunday).
  static int weekdayOf(String localDate) => parseDateOnly(localDate).weekday;

  /// Returns the `YYYY-MM-DD` date of the first day of the week containing
  /// [localDate], aligned to [weekStartsOn] (`1` Mon .. `7` Sun).
  static String startOfWeek(String localDate, int weekStartsOn) {
    final normalizedStart = weekStartsOn.clamp(1, 7);
    final weekday = weekdayOf(localDate);
    final offset = (weekday - normalizedStart + 7) % 7;
    return addDays(localDate, -offset);
  }

  static String endOfWeek(String localDate, int weekStartsOn) {
    return addDays(startOfWeek(localDate, weekStartsOn), 6);
  }

  static String startOfMonth(String localDate) {
    final d = parseDateOnly(localDate);
    return _formatParts(d.year, d.month, 1);
  }

  static String endOfMonth(String localDate) {
    final d = parseDateOnly(localDate);
    return formatDateOnly(DateTime.utc(d.year, d.month + 1, 0));
  }

  /// Month key `YYYY-MM` for monthly frequency grouping.
  static String monthKey(String localDate) => localDate.substring(0, 7);

  static String addMonthsToMonthStart(String monthStartDate, int months) {
    final d = parseDateOnly(monthStartDate);
    return formatDateOnly(DateTime.utc(d.year, d.month + months, 1));
  }

  static List<String> datesInRange(String startDate, String endDate) {
    final totalDays = daysBetween(startDate, endDate);
    if (totalDays < 0) {
      return const [];
    }
    return List<String>.generate(
      totalDays + 1,
      (index) => addDays(startDate, index),
      growable: false,
    );
  }

  static String _formatParts(int year, int month, int day) {
    final y = year.toString().padLeft(4, '0');
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
