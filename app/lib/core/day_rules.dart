// Which day a log belongs to, and when a day closes. The Dart port of src/core/day-rules.ts
// (ADR 0011 rules 1 to 4, ADR 0029), checked against test/fixtures/core-cases.json.
//
// Ankr's day starts at the first log, and a log before the cutoff (5 AM by default) still counts
// for the previous day. It ends at Going to bed, or closes itself at midnight if Going to bed was
// never tapped; a log after the close and before the cutoff counts for the closed day, "during the
// night", and does not reopen it.

import 'local_time.dart';
import 'types.dart';

/// Going to bed is offered from 9 PM local time.
const goingToBedFromMinutes = 21 * 60;

/// The day a log at [utcMs] counts for: its local date in [zone], or the date before when the
/// local time is earlier than the cutoff ([cutoffMinutes] after midnight).
DayKey dayFor(int utcMs, String zone, int cutoffMinutes) {
  final local = localParts(utcMs, zone);
  final key = toDayKey(local.year, local.month, local.day);
  return local.hour * 60 + local.minute < cutoffMinutes
      ? addDays(key, -1)
      : key;
}

/// Minutes since the start of the log's own day, on a clock that runs past midnight: 9:00 is 540,
/// and 1:00 before the cutoff is 1500 (25:00).
int minutesIntoDay(int utcMs, String zone, int cutoffMinutes) {
  final minute = localMinuteOfDay(utcMs, zone);
  return minute < cutoffMinutes ? minute + minutesPerDay : minute;
}

/// The instant [day] closes on its own if Going to bed is never tapped: the midnight that ends it.
int autoCloseAt(DayKey day, String zone) {
  final next = parseDayKey(addDays(day, 1));
  return zonedTimeToUtc(
    LocalParts(
      year: next.year,
      month: next.month,
      day: next.day,
      hour: 0,
      minute: 0,
    ),
    zone,
  );
}

/// Whether Today offers Going to bed for [day] now: still open, the day a log right now would
/// count for, and 9 PM or later.
bool canGoToBed(
  DayKey day,
  ClosedDay? closed,
  String zone,
  int cutoffMinutes,
  Clock clock,
) {
  if (closed != null) return false;
  final now = clock.now();
  return dayFor(now, zone, cutoffMinutes) == day &&
      minutesIntoDay(now, zone, cutoffMinutes) >= goingToBedFromMinutes &&
      now < autoCloseAt(day, zone);
}

/// The close record for tapping Going to bed now.
ClosedDay goToBed(String userId, DayKey day, Clock clock) => ClosedDay(
  userId: userId,
  day: day,
  closedAt: clock.now(),
  closedBy: ClosedBy.bed,
);

/// The midnight auto-close for [day] if it is due and the day is not closed yet; otherwise null.
/// `closedAt` is the midnight itself, so later logs show as "during the night".
ClosedDay? autoCloseIfDue(
  String userId,
  DayKey day,
  ClosedDay? closed,
  String zone,
  Clock clock,
) {
  if (closed != null) return null;
  final midnight = autoCloseAt(day, zone);
  return clock.now() >= midnight
      ? ClosedDay(
          userId: userId,
          day: day,
          closedAt: midnight,
          closedBy: ClosedBy.auto,
        )
      : null;
}

/// Whether a log for a closed day was made after it closed ("during the night").
bool isDuringTheNight(int startedAt, ClosedDay? closed) =>
    closed != null && startedAt > closed.closedAt;
