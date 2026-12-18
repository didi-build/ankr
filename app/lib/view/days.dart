// What Looking back shows, from the days with logs in a range (Rhythm's Days: Photos and Trends);
// the twin of src/app/view/days.ts. Pure: names and gaps come from the Worker's answer; this only
// shapes them. Gentle numbers only: no scores and no targets.

import '../core/day_rules.dart';
import '../core/entry_rules.dart';
import '../core/local_time.dart';
import '../data/models.dart';
import 'format.dart';

/// Where a time sits on a Days track, which runs from 6 am to 2 am the next day, as a share of
/// the track (0 to 1). [hour] is hours since the day's midnight, so 1:30 am the next day is 25.5.
/// Drawn with the item's left edge at `share * (track - itemWidth)`, so items stay on the card.
double trackShare(double hour) => ((hour - 6) / 20).clamp(0, 1);

/// One row of the week dots: "Mon" and each log's time as hours since the day's midnight.
typedef WeekDay = ({String day, List<double> hours});

double _hourOf(DayEntryView e, String zone, int cutoffMinutes) =>
    minutesIntoDay(e.startedAt, e.tz.isEmpty ? zone : e.tz, cutoffMinutes) / 60;

/// The seven days ending [today], oldest first, each with its logs' times.
List<WeekDay> buildWeek(
  List<DayView> days,
  DayKey today,
  String zone,
  int cutoffMinutes,
) {
  final byDay = {for (final d in days) d.day: d};
  return [
    for (var i = 0; i < 7; i++)
      () {
        final day = addDays(today, i - 6);
        return (
          day: shortWeekday(day),
          hours: [
            for (final e in byDay[day]?.entries ?? const <DayEntryView>[])
              _hourOf(e, zone, cutoffMinutes),
          ],
        );
      }(),
  ];
}

/// The bento under the week dots.
typedef TrendSummary = ({
  /// "3h 50m", or "–" with no gaps this week.
  String averageGap,

  /// "Your rhythm is 3 to 4 h."
  String rhythmNote,
  ({String time, String period}) firstLog,
  ({String time, String period}) lastLog,

  /// "~4"
  String logsPerDay,

  /// Logs on each of the last seven days, oldest first; the last is today (so far).
  List<int> dailyCounts,
});

double _average(Iterable<num> values) =>
    values.isEmpty ? 0 : values.fold<num>(0, (a, b) => a + b) / values.length;

/// "3", or "2.5".
String _hours(int ms) {
  final h = ms / hourMs;
  return h == h.roundToDouble() ? '${h.round()}' : '$h';
}

TrendSummary buildSummary(
  List<DayView> days,
  DayKey today,
  String zone,
  int cutoffMinutes, [
  NudgeTiming? timing,
]) {
  final week = [for (var i = 0; i < 7; i++) addDays(today, i - 6)];
  final inWeek = [
    for (final d in days)
      if (week.contains(d.day) && d.entries.isNotEmpty) d,
  ];
  final gaps = [
    for (final d in inWeek)
      for (final e in d.entries)
        if (e.gapMs != null) e.gapMs!,
  ];
  int minute(DayEntryView e) =>
      minutesIntoDay(e.startedAt, e.tz.isEmpty ? zone : e.tz, cutoffMinutes);
  // Today is still going, so its first log counts but its last does not.
  final firsts = [for (final d in inWeek) minute(d.entries.first)];
  final fullDays = [
    for (final d in inWeek)
      if (d.day != today) d,
  ];
  final lasts = [for (final d in fullDays) minute(d.entries.last)];
  const none = (time: '–', period: '');
  return (
    averageGap: gaps.isEmpty ? '–' : duration(_average(gaps).round()),
    rhythmNote:
        'Your rhythm is ${_hours(timing?.nudgeAfterMs ?? nextWindowOpensAfterMs)} to '
        '${_hours(timing?.softReminderMs ?? nextWindowClosesAfterMs)} h.',
    firstLog: firsts.isEmpty ? none : minuteAsClock(_average(firsts).round()),
    lastLog: lasts.isEmpty ? none : minuteAsClock(_average(lasts).round()),
    logsPerDay: fullDays.isEmpty
        ? '–'
        : '~${_average([for (final d in fullDays) d.entries.length]).round()}',
    dailyCounts: [
      for (final day in week)
        days.where((d) => d.day == day).firstOrNull?.entries.length ?? 0,
    ],
  );
}
