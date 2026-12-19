// What the home screen widget shows (ADR 0030), as a plan the phone can follow with the app closed:
// today's log times (the rope's knots) and a list of phases, each from a time on. The widget
// (AnkrWidget.kt) takes the last phase that has started and, for a gap phase, works out "2h 40m"
// from the clock. The words follow Today (today.dart):
//
//   gap      "2h 40m" · "since lunch"; from the next window's opening, "Snack time" in accent
//   closed   "Day closed" · "Back tomorrow", from Going to bed or the midnight auto-close
//   next     "Breakfast" · "is next", before the first log and once the next day starts
//
// Pure: names, windows and the close come from lib/core, the same rules Today uses.

import '../core/day_rules.dart';
import '../core/entry_rules.dart';
import '../core/local_time.dart';
import '../core/types.dart';
import '../data/models.dart';
import 'today.dart' show capitalised, effectiveClose, nextWindowName, shortName;

/// The plan's format; the widget ignores a plan with a version it doesn't know.
const homeWidgetVersion = 1;

/// One stretch of the day on the widget, from [at] (UTC ms) until the next phase starts.
class WidgetPhase {
  const WidgetPhase.gap({
    required this.at,
    required int this.since,
    required this.sub,
    this.accent = false,
  }) : big = null,
       tile = null,
       ropeEnd = null,
       bare = false;

  const WidgetPhase.text({
    required this.at,
    required String this.big,
    required String this.tile,
    required this.sub,
    this.ropeEnd,
    this.bare = false,
  }) : since = null,
       accent = false;

  final int at;

  /// For a gap: the last log's time; the widget shows the time since it ("2h 40m").
  final int? since;

  /// For text: the big line ("Day closed") and the 1×1 tile's two lines ("Day\nclosed").
  final String? big;
  final String? tile;

  /// The small line under it.
  final String sub;

  /// The small line in Sea glass text ("Snack time").
  final bool accent;

  /// Where the 2×2's rope ends, at its anchor, once the day is closed: the close. Null: now.
  final int? ropeEnd;

  /// The day hasn't started: a bare rope, no knots.
  final bool bare;

  Map<String, Object?> toJson() => {
    'at': at,
    if (since != null) 'since': since,
    if (big != null) 'big': big,
    if (tile != null) 'tile': tile,
    'sub': sub,
    if (accent) 'accent': true,
    if (ropeEnd != null) 'ropeEnd': ropeEnd,
    if (bare) 'bare': true,
  };
}

/// The widget's plan for [view] (the day on the phone: the server's day plus logs saved here) as
/// of [clock]'s now. [pendingCloseAt] is a Going to bed still waiting to send.
Map<String, Object?> homeWidgetFor(
  DayView view, {
  required String zone,
  required int cutoffMinutes,
  required Clock clock,
  NudgeTiming? timing,
  int? pendingCloseAt,
}) {
  final day = view.entries.where((e) => !e.duringTheNight).toList();
  final nextDay = _nextDayStartsAt(view.day, zone, cutoffMinutes);
  final closed = effectiveClose(
    view,
    zone,
    clock,
    pendingCloseAt: pendingCloseAt,
  );
  final closesAt = closed?.closedAt ?? autoCloseAt(view.day, zone);

  const next = WidgetPhase.text(
    at: 0,
    big: 'Breakfast',
    tile: 'Next:\nbreakfast',
    sub: 'is next',
    bare: true,
  );
  WidgetPhase nextDayFrom(int at) => WidgetPhase.text(
    at: at,
    big: next.big!,
    tile: next.tile!,
    sub: next.sub,
    bare: true,
  );

  if (day.isEmpty) {
    return _plan(day, [next]);
  }

  final last = day.last;
  final closedPhase = WidgetPhase.text(
    at: closesAt,
    big: 'Day closed',
    tile: 'Day\nclosed',
    sub: 'Back tomorrow',
    ropeEnd: closesAt,
  );
  final phases = <WidgetPhase>[
    WidgetPhase.gap(
      at: last.startedAt,
      since: last.startedAt,
      sub: 'since ${shortName(last.name)}',
    ),
  ];
  if (closed == null) {
    final window = nextWindowForDay(day, null, timing);
    if (window != null && window.opensAt < closesAt) {
      final name = nextWindowName(day, window, zone, cutoffMinutes);
      phases.add(
        WidgetPhase.gap(
          at: window.opensAt,
          since: last.startedAt,
          sub: '${capitalised(shortName(name))} time',
          accent: true,
        ),
      );
    }
  }
  phases
    ..add(closedPhase)
    ..add(nextDayFrom(nextDay));
  return _plan(day, phases);
}

Map<String, Object?> _plan(List<DayEntryView> day, List<WidgetPhase> phases) =>
    {
      'type': 'ankr.widget',
      'version': homeWidgetVersion,
      'logs': [for (final e in day) e.startedAt],
      'phases': [for (final p in phases) p.toJson()],
    };

/// When the day after [day] starts: the cutoff on the next date (5 AM by default).
int _nextDayStartsAt(DayKey day, String zone, int cutoffMinutes) {
  final next = parseDayKey(addDays(day, 1));
  return zonedTimeToUtc(
    LocalParts(
      year: next.year,
      month: next.month,
      day: next.day,
      hour: cutoffMinutes ~/ 60,
      minute: cutoffMinutes % 60,
    ),
    zone,
  );
}
