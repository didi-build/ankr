// The time on Add's review, changed by hand ("I ate at 12:30, I'm only logging it now"); the twin
// of src/app/view/time-pick.ts.
//
// The phone's time picker gives a clock time with no date. It is read as the latest such time
// that is not after `now`, so 11:40 pm picked at 12:20 am means last night, and a log is never in
// the future (the API refuses those). It must also fall in the same app day as `now` (days end at
// the cutoff, ADR 0011), so an entry can't be moved into a day that has already ended.

import '../core/day_rules.dart';
import '../core/local_time.dart';

enum PickRefused { otherDay, invalid }

sealed class PickedTime {
  const PickedTime();
}

final class Picked extends PickedTime {
  const Picked(this.at);

  /// UTC ms.
  final int at;

  @override
  bool operator ==(Object other) => other is Picked && other.at == at;

  @override
  int get hashCode => at.hashCode;

  @override
  String toString() => 'Picked($at)';
}

final class Refused extends PickedTime {
  const Refused(this.reason);

  final PickRefused reason;

  @override
  bool operator ==(Object other) => other is Refused && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;

  @override
  String toString() => 'Refused($reason)';
}

PickedTime pickTime(
  int hour,
  int minute,
  int now,
  String zone,
  int cutoffMinutes,
) {
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
    return const Refused(PickRefused.invalid);
  }
  final today = localParts(now, zone);
  LocalParts on(LocalParts d) => LocalParts(
    year: d.year,
    month: d.month,
    day: d.day,
    hour: hour,
    minute: minute,
  );
  var at = zonedTimeToUtc(on(today), zone);
  if (at > now) {
    at = zonedTimeToUtc(on(localParts(at - 24 * hourMs, zone)), zone);
  }
  if (dayFor(at, zone, cutoffMinutes) != dayFor(now, zone, cutoffMinutes)) {
    return const Refused(PickRefused.otherDay);
  }
  return Picked(at);
}
