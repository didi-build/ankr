// The shapes the day and gap rules work on, mirroring src/core/types.ts and src/core/ports.ts.

import 'local_time.dart';

/// The source of "now", so rules are tested with a fixed time.
abstract interface class Clock {
  /// UTC ms.
  int now();
}

/// The phone's real clock.
class SystemClock implements Clock {
  const SystemClock();

  @override
  int now() => DateTime.now().millisecondsSinceEpoch;
}

/// A clock stopped at one instant, for tests.
class FixedClock implements Clock {
  const FixedClock(this.at);

  final int at;

  @override
  int now() => at;
}

/// How a day closed: Going to bed, or the midnight auto-close.
enum ClosedBy { bed, auto }

/// A closed day.
class ClosedDay {
  const ClosedDay({
    required this.userId,
    required this.day,
    required this.closedAt,
    required this.closedBy,
  });

  final String userId;
  final DayKey day;

  /// UTC ms the day closed.
  final int closedAt;
  final ClosedBy closedBy;

  @override
  bool operator ==(Object other) =>
      other is ClosedDay &&
      other.userId == userId &&
      other.day == day &&
      other.closedAt == closedAt &&
      other.closedBy == closedBy;

  @override
  int get hashCode => Object.hash(userId, day, closedAt, closedBy);
}

/// What the rules need from an entry: its id, its first photo's instant and its time zone.
abstract interface class TimedEntry {
  String get id;

  /// UTC ms of the entry's first photo.
  int get startedAt;

  /// IANA time zone the entry was logged in.
  String get tz;
}

/// 5 AM, the default cutoff (`day_cutoff_minutes` = 300).
const defaultDayCutoffMinutes = 300;
