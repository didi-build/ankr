// Local wall-clock time for an instant in an IANA time zone, and back. The Dart port of
// src/core/local-time.ts (ADR 0011, ADR 0029): same rules, checked against the same cases
// (test/fixtures/core-cases.json). This is the only place the app converts between UTC and
// local time.
//
// Pure: it reads the IANA database from the `timezone` package, which `initTimeZones` loads once
// at start-up. No clock, no I/O.

import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// A calendar day as `YYYY-MM-DD`, the form the server stores.
typedef DayKey = String;

const minuteMs = 60000;
const hourMs = 60 * minuteMs;
const minutesPerDay = 24 * 60;

bool _loaded = false;

/// Loads the time-zone database. Call once before any other function here.
void initTimeZones() {
  if (_loaded) return;
  tzdata.initializeTimeZones();
  _loaded = true;
}

/// A wall-clock date and time.
class LocalParts {
  const LocalParts({
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.minute,
  });

  final int year;

  /// 1 to 12.
  final int month;

  /// 1 to 31.
  final int day;

  /// 0 to 23.
  final int hour;

  /// 0 to 59.
  final int minute;

  @override
  bool operator ==(Object other) =>
      other is LocalParts &&
      other.year == year &&
      other.month == month &&
      other.day == day &&
      other.hour == hour &&
      other.minute == minute;

  @override
  int get hashCode => Object.hash(year, month, day, hour, minute);

  @override
  String toString() => '$year-$month-$day $hour:$minute';
}

/// True when [zone] is an IANA zone the database knows, such as `America/Toronto`.
bool isValidTimeZone(String zone) {
  try {
    tz.getLocation(zone);
    return true;
  } on tz.LocationNotFoundException {
    return false;
  }
}

/// The zone's offset from UTC at instant [utcMs], in ms. Throws for an unknown zone.
int _offsetAt(int utcMs, String zone) =>
    tz.getLocation(zone).timeZone(utcMs).offset.inMilliseconds;

/// The wall-clock date and time at instant [utcMs] in [zone].
LocalParts localParts(int utcMs, String zone) {
  final shifted = DateTime.fromMillisecondsSinceEpoch(
    utcMs + _offsetAt(utcMs, zone),
    isUtc: true,
  );
  return LocalParts(
    year: shifted.year,
    month: shifted.month,
    day: shifted.day,
    hour: shifted.hour,
    minute: shifted.minute,
  );
}

/// Minutes since local midnight (0 to 1439) at instant [utcMs] in [zone].
int localMinuteOfDay(int utcMs, String zone) {
  final p = localParts(utcMs, zone);
  return p.hour * 60 + p.minute;
}

int _utcMs(int year, int month, int day, int hour, int minute) =>
    DateTime.utc(year, month, day, hour, minute).millisecondsSinceEpoch;

/// The UTC instant of a wall-clock time in [zone]. In a daylight-saving gap (a time that never
/// happened) the instant just after the gap; for a time that happened twice, the first one.
int zonedTimeToUtc(LocalParts local, String zone) {
  final asIfUtc = _utcMs(
    local.year,
    local.month,
    local.day,
    local.hour,
    local.minute,
  );
  int offsetAt(int utcMs) {
    final p = localParts(utcMs, zone);
    return _utcMs(p.year, p.month, p.day, p.hour, p.minute) - utcMs;
  }

  final first = asIfUtc - offsetAt(asIfUtc);
  final second = asIfUtc - offsetAt(first);
  if (first == second) return first;
  bool shows(int utcMs) => offsetAt(utcMs) + utcMs == asIfUtc;
  final early = first < second ? first : second;
  final late = first < second ? second : first;
  return shows(early) ? early : late;
}

/// `YYYY-MM-DD` for a calendar date.
DayKey toDayKey(int year, int month, int day) =>
    '${year.toString().padLeft(4, '0')}-'
    '${month.toString().padLeft(2, '0')}-'
    '${day.toString().padLeft(2, '0')}';

/// The calendar date in a `YYYY-MM-DD` key. Throws on a malformed or impossible date.
({int year, int month, int day}) parseDayKey(DayKey key) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
  if (match == null) throw RangeError('Not a YYYY-MM-DD day: $key');
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final check = DateTime.utc(year, month, day);
  if (check.month != month || check.day != day) {
    throw RangeError('Not a real date: $key');
  }
  return (year: year, month: month, day: day);
}

/// The day key [days] calendar days after [key] (negative for before).
DayKey addDays(DayKey key, int days) {
  final d = parseDayKey(key);
  final shifted = DateTime.utc(d.year, d.month, d.day + days);
  return toDayKey(shifted.year, shifted.month, shifted.day);
}
