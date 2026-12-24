// What Looking back shows, from the days with logs in a range (Rhythm's Days: Photos and Trends);
// the twin of src/app/view/days.ts. Pure: names and gaps come from the Worker's answer; this only
// shapes them. Gentle numbers only: no scores and no targets.

import 'dart:math' as math;

import '../core/day_rules.dart';
import '../core/entry_rules.dart';
import '../core/local_time.dart';
import '../data/models.dart';
import 'format.dart';
import 'photos.dart';
import 'routine_history.dart';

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

/// One log on a day strip.
typedef DayLog = ({
  String id,

  /// Hours since the day's midnight (25.5 = 1:30 am the next day).
  double hour,

  /// "12:10"
  String time,
  String name,
  List<PhotoLook> photos,

  /// Every photo with its time, and the note, for when it is opened.
  List<LogPhoto> opened,
  String note,
});

/// One day on Looking back › Photos.
typedef DayStripData = ({
  /// "Today", "Yesterday", "Sunday", or "Tue, Dec 1" further back.
  String label,

  /// "10:30 am to 12:50 am", or "9:40 am · so far" today.
  String meta,

  /// "Gaps: 3h 45m · 10h 35m", or "One log".
  String gaps,
  List<DayLog> logs,

  /// Its commitments (the gym), as tiles among the logs (ADR 0031).
  List<CommitmentDay> commitments,
});

String _stripLabel(DayKey day, DayKey today) {
  if (day == today) return 'Today';
  if (day == addDays(today, -1)) return 'Yesterday';
  if (day.compareTo(addDays(today, -6)) >= 0) return weekdayName(day);
  return shortDayLabel(day);
}

/// A strip's label inside a sentence: "today", "yesterday", "Monday", "Tue, Dec 1".
String dayInLine(String label) => switch (label) {
  'Today' || 'Yesterday' => label.toLowerCase(),
  _ => label,
};

/// One strip per day with logs or a routine (the wake alarm, a commitment), newest first.
List<DayStripData> buildStrips(
  List<DayView> days,
  DayKey today,
  String zone,
  int cutoffMinutes, {
  Map<DayKey, RoutineHistoryDay> routine = const {},
}) {
  final known = {for (final d in days) d.day};
  final withLogs = [
    for (final d in days)
      if (d.entries.isNotEmpty || routine.containsKey(d.day)) d,
    for (final day in routine.keys)
      if (!known.contains(day))
        DayView(day: day, closed: null, entries: const []),
  ]..sort((a, b) => b.day.compareTo(a.day));
  String tzOf(DayEntryView e) => e.tz.isEmpty ? zone : e.tz;
  return [
    for (final d in withLogs)
      () {
        final first = d.entries.firstOrNull;
        final last = d.entries.lastOrNull;
        final gaps = [
          for (final e in d.entries)
            if (e.gapMs != null) duration(e.gapMs!),
        ];
        final up = routine[d.day]?.up;
        final logs = first == null || last == null
            ? null
            : d.day == today
            ? '${clockWithPeriod(first.startedAt, tzOf(first))} · so far'
            : '${clockWithPeriod(first.startedAt, tzOf(first))} to '
                  '${clockWithPeriod(last.startedAt, tzOf(last))}';
        return (
          label: _stripLabel(d.day, today),
          meta: [?up, ?logs].join(' · '),
          gaps: d.entries.isEmpty
              ? 'No logs'
              : gaps.isEmpty
              ? 'One log'
              : '${gaps.length == 1 ? 'Gap' : 'Gaps'}: ${gaps.join(' · ')}',
          commitments: routine[d.day]?.commitments ?? const [],
          logs: [
            for (final e in d.entries)
              (
                id: e.id,
                hour: _hourOf(e, zone, cutoffMinutes),
                time: clockTime(e.startedAt, tzOf(e)),
                name: e.name.label,
                photos: photosOf(e.photos),
                opened: _logPhotos(e, tzOf(e)),
                note: e.note ?? '',
              ),
          ],
        );
      }(),
  ];
}

/// A photo of an opened log: "12:10" for the first, "+12 min" for later ones.
typedef LogPhoto = ({PhotoLook look, String label});

List<LogPhoto> _logPhotos(DayEntryView entry, String tz) {
  final sorted = [...entry.photos]
    ..sort((a, b) => a.position.compareTo(b.position));
  return [
    // A log with no photo still shows its plate.
    if (sorted.isEmpty)
      (look: const PhotoLook(), label: clockTime(entry.startedAt, tz)),
    for (final (i, p) in sorted.indexed)
      (
        look: photoOf(p, i),
        label: i == 0
            ? clockTime(p.takenAt, tz)
            : '+${math.max(0, ((p.takenAt - sorted.first.takenAt) / minuteMs).round())} min',
      ),
  ];
}
