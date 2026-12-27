// What Today and Looking back show about one day's entries: names, gaps, the next eating window
// and whether a new photo joins the last entry. The Dart port of src/core/entry-rules.ts
// (ADR 0011 rules 5 to 9, ADR 0029), checked against test/fixtures/core-cases.json.

import 'day_rules.dart';
import 'local_time.dart';
import 'types.dart';

/// An entry's name, by its time in the day.
enum EntryName {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner'),
  morningSnack('Morning snack'),
  afternoonSnack('Afternoon snack'),
  eveningSnack('Evening snack'),
  lateSnack('Late snack');

  const EntryName(this.label);

  /// The name as the screens show it.
  final String label;
}

/// Minutes into the day (see [minutesIntoDay]); [to] is exclusive.
typedef _Window = ({int from, int to});

/// Breakfast: the day's first log, if it is before 11:30.
const breakfastBefore = 11 * 60 + 30;
const _lunch = (from: 11 * 60 + 30, to: 14 * 60 + 30);

/// The dinner window ends at 9:30 pm; from then a nudge offers Going to bed.
const dinnerEndsMinutes = 21 * 60 + 30;
const _dinner = (from: 17 * 60 + 30, to: dinnerEndsMinutes);
const _snacks = [
  (before: 12 * 60, name: EntryName.morningSnack),
  (before: 17 * 60 + 30, name: EntryName.afternoonSnack),
  (before: 24 * 60, name: EntryName.eveningSnack),
];

/// The countdown targets 3 to 4 hours after the last entry's first photo.
const nextWindowOpensAfterMs = 3 * hourMs;
const nextWindowClosesAfterMs = 4 * hourMs;

/// A photo this close after the last entry's first photo is offered as part of it.
const joinLastEntryWithinMs = 60 * minuteMs;

bool _inWindow(int minute, _Window window) =>
    minute >= window.from && minute < window.to;

EntryName _snackName(int minute) {
  for (final snack in _snacks) {
    if (minute < snack.before) return snack.name;
  }
  return EntryName.lateSnack;
}

/// Entries oldest first (ties by id, so the order is always the same).
List<T> sortEntries<T extends TimedEntry>(Iterable<T> entries) {
  final sorted = [...entries];
  sorted.sort((a, b) {
    final byTime = a.startedAt.compareTo(b.startedAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return sorted;
}

/// Names for one day's entries, given oldest first. The first log is Breakfast if before 11:30;
/// the first in the lunch window is Lunch and the first in the dinner window is Dinner; any other
/// log is a snack named by its time.
List<EntryName> nameEntries(List<TimedEntry> entries, int cutoffMinutes) =>
    namesAt([
      for (final e in entries) minutesIntoDay(e.startedAt, e.tz, cutoffMinutes),
    ]);

/// The same, from the entries' [minutes] into the day.
List<EntryName> namesAt(List<int> minutes) {
  var hadLunch = false;
  var hadDinner = false;
  return [
    for (final (i, minute) in minutes.indexed)
      () {
        if (i == 0 && minute < breakfastBefore) return EntryName.breakfast;
        if (!hadLunch && _inWindow(minute, _lunch)) {
          hadLunch = true;
          return EntryName.lunch;
        }
        if (!hadDinner && _inWindow(minute, _dinner)) {
          hadDinner = true;
          return EntryName.dinner;
        }
        return _snackName(minute);
      }(),
  ];
}

/// The gap before each entry (oldest first) in ms, or null for the day's first entry.
List<int?> gapsBetween(List<TimedEntry> entries) => [
  for (var i = 0; i < entries.length; i++)
    i == 0 ? null : entries[i].startedAt - entries[i - 1].startedAt,
];

/// When the nudge rings and the soft reminder follows, after a log, and when nudges stop for the
/// night (Settings, My rhythm; src/core/alerts.ts `NudgeTiming`).
class NudgeTiming {
  const NudgeTiming({
    required this.nudgeAfterMs,
    required this.softReminderMs,
    this.stopAtMinutes = 0,
  });

  final int nudgeAfterMs;
  final int softReminderMs;

  /// No nudges from this time on (minutes after midnight; 0 is the day's end).
  final int stopAtMinutes;
}

/// An eating window, in UTC ms. [opensAt] is inside it, [closesAt] is not.
class EatingWindow {
  const EatingWindow({required this.opensAt, required this.closesAt});

  final int opensAt;
  final int closesAt;

  @override
  bool operator ==(Object other) =>
      other is EatingWindow &&
      other.opensAt == opensAt &&
      other.closesAt == closesAt;

  @override
  int get hashCode => Object.hash(opensAt, closesAt);
}

/// The next eating window after an entry whose first photo was at [startedAt]: it opens with the
/// nudge and closes with the soft reminder (3 h and 4 h by default).
EatingWindow nextWindowAfter(int startedAt, [NudgeTiming? timing]) =>
    EatingWindow(
      opensAt: startedAt + (timing?.nudgeAfterMs ?? nextWindowOpensAfterMs),
      closesAt: startedAt + (timing?.softReminderMs ?? nextWindowClosesAfterMs),
    );

/// Today's next window: after the last entry, or null with no entries or a closed day.
EatingWindow? nextWindowForDay(
  List<TimedEntry> entries,
  ClosedDay? closed, [
  NudgeTiming? timing,
]) {
  if (closed != null || entries.isEmpty) return null;
  return nextWindowAfter(sortEntries(entries).last.startedAt, timing);
}

/// Where now falls against an eating window.
sealed class Countdown {
  const Countdown();
}

/// Before the window: time until it opens.
class BeforeWindow extends Countdown {
  const BeforeWindow(this.msUntilOpen);
  final int msUntilOpen;
}

/// In the window: time until it closes.
class InWindow extends Countdown {
  const InWindow(this.msUntilClose);
  final int msUntilClose;
}

/// After the window: time since it closed.
class AfterWindow extends Countdown {
  const AfterWindow(this.msSinceClose);
  final int msSinceClose;
}

Countdown countdown(EatingWindow window, Clock clock) {
  final now = clock.now();
  if (now < window.opensAt) return BeforeWindow(window.opensAt - now);
  if (now < window.closesAt) return InWindow(window.closesAt - now);
  return AfterWindow(now - window.closesAt);
}

/// Whether a photo taken at [takenAt] is offered as part of the last entry: at most an hour after
/// that entry's first photo, not before it, and for the same day.
bool offersJoinLastEntry(
  ({int startedAt, DayKey day}) last,
  int takenAt,
  String zone,
  int cutoffMinutes,
) {
  final after = takenAt - last.startedAt;
  return after >= 0 &&
      after <= joinLastEntryWithinMs &&
      dayFor(takenAt, zone, cutoffMinutes) == last.day;
}

/// One entry on a day's timeline.
class TimelineItem<T extends TimedEntry> {
  const TimelineItem({
    required this.entry,
    required this.name,
    required this.gapMs,
    required this.duringTheNight,
  });

  final T entry;
  final EntryName name;

  /// ms since the previous entry's first photo; null for the first entry.
  final int? gapMs;

  /// Made after Going to bed (or the auto-close): shown under the bedtime marker.
  final bool duringTheNight;
}

/// One day's timeline as Today and Looking back show it, oldest first.
List<TimelineItem<T>> describeDay<T extends TimedEntry>(
  List<T> entries,
  ClosedDay? closed,
  int cutoffMinutes,
) {
  final sorted = sortEntries(entries);
  final names = nameEntries(sorted, cutoffMinutes);
  final gaps = gapsBetween(sorted);
  return [
    for (var i = 0; i < sorted.length; i++)
      TimelineItem(
        entry: sorted[i],
        name: names[i],
        gapMs: gaps[i],
        duringTheNight: isDuringTheNight(sorted[i].startedAt, closed),
      ),
  ];
}
