// What Today shows, from one day's answer and the clock (ADR 0011; Rhythm's Today states). The
// Dart twin of src/app/view/today.ts:
//
//   no logs yet          "Next: breakfast", with an open window to log the first meal
//   before the window    "Next: snack", counting down to when the window opens
//   in or after window   "Snack time", gently; nothing is ever "missed"
//   9 PM on              "Winding down", with Going to bed
//   closed               "Day closed" at bed, night logs under the bedtime marker
//
// Pure: names, gaps and windows come from lib/core; this only shapes them for the screen.

import '../core/day_rules.dart';
import '../core/entry_rules.dart';
import '../core/local_time.dart';
import '../core/nudges.dart';
import '../core/types.dart';
import '../data/models.dart';
import 'format.dart';
import 'photos.dart';

/// One row of the day timeline, top to bottom (components/timeline/Timeline.tsx).
sealed class TimelineRow {
  const TimelineRow();
}

/// A logged entry: its card.
final class EntryRow extends TimelineRow {
  const EntryRow({
    required this.at,
    required this.id,
    required this.time,
    required this.name,
    required this.note,
    required this.photos,
    this.onPhone = false,
  });

  /// When it was (UTC ms), as on every row that stands at a time.
  final int at;
  final String id;

  /// Clock time of the entry's first photo, "12:10".
  final String time;
  final String name;
  final String note;
  final List<PhotoLook> photos;

  /// Still waiting on this phone to send (ADR 0010's "waiting to send").
  final bool onPhone;

  EntryRow sentFrom({required bool onPhone}) => EntryRow(
    at: at,
    id: id,
    time: time,
    name: name,
    note: note,
    photos: photos,
    onPhone: onPhone,
  );
}

/// The time between two entries, drawn to scale.
final class GapRow extends TimelineRow {
  const GapRow({required this.minutes, required this.label});

  final double minutes;
  final String label;
}

/// From the last entry to now, in accent, growing toward the next window.
final class LiveRow extends TimelineRow {
  const LiveRow({required this.minutes, required this.label});

  final double minutes;
  final String label;
}

/// The next eating window; [open] once it has started.
final class NextRow extends TimelineRow {
  const NextRow({
    required this.at,
    required this.time,
    required this.name,
    required this.note,
    required this.open,
  });

  /// When it opens, or now once it has.
  final int at;
  final String time;
  final String name;
  final String note;
  final bool open;
}

/// A marker on the rail: Bed.
final class MarkRow extends TimelineRow {
  const MarkRow({required this.at, required this.time, required this.label});

  final int at;
  final String time;
  final String label;
}

/// One page of the entry pager: an entry full screen.
class PagerEntry {
  const PagerEntry({
    required this.id,
    required this.time,
    required this.dateLabel,
    required this.name,
    required this.note,
    required this.photos,
    this.gapLabel,
  });

  final String id;

  /// "12:10"
  final String time;

  /// "Monday, Dec 14"
  final String dateLabel;
  final String name;
  final String note;
  final List<PhotoLook> photos;

  /// "2h 30m after breakfast", when there is an entry before it.
  final String? gapLabel;
}

/// "in 48 min · next nudge at 3:10"
typedef TodayCountdown = ({String value, String around});

class TodayView {
  const TodayView({
    required this.dateLabel,
    required this.headline,
    required this.rows,
    this.pages = const [],
    this.countdown,
    this.sub,
    this.showBed = false,
  });

  final String dateLabel;
  final String headline;
  final TodayCountdown? countdown;
  final String? sub;
  final bool showBed;
  final List<TimelineRow> rows;

  /// Every entry as a pager page, in order.
  final List<PagerEntry> pages;
}

/// "Next: snack" says "snack" for any snack name, and the meal's own name otherwise.
String shortName(EntryName name) =>
    name.label.endsWith('snack') ? 'snack' : name.label.toLowerCase();

String capitalised(String word) =>
    word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);

/// The day's close: the stored one, a Going to bed still waiting to send ([pendingCloseAt]), or
/// the midnight auto-close once it is due (ADR 0011).
ClosedDay? effectiveClose(
  DayView view,
  String zone,
  Clock clock, {
  int? pendingCloseAt,
}) {
  final closed = view.closed;
  if (closed != null) {
    return ClosedDay(
      userId: '',
      day: view.day,
      closedAt: closed.closedAt,
      closedBy: closed.closedBy,
    );
  }
  if (pendingCloseAt != null) {
    return ClosedDay(
      userId: '',
      day: view.day,
      closedAt: pendingCloseAt,
      closedBy: ClosedBy.bed,
    );
  }
  final midnight = autoCloseAt(view.day, zone);
  return clock.now() >= midnight
      ? ClosedDay(
          userId: '',
          day: view.day,
          closedAt: midnight,
          closedBy: ClosedBy.auto,
        )
      : null;
}

EntryRow _entryRow(DayEntryView entry, String zone) => EntryRow(
  at: entry.startedAt,
  id: entry.id,
  time: clockTime(entry.startedAt, entry.tz.isEmpty ? zone : entry.tz),
  name: entry.name.label,
  note: entry.note ?? '',
  photos: photosOf(entry.photos),
);

GapRow _gap(int ms) => GapRow(minutes: ms / minuteMs, label: duration(ms));

/// Entries with the gap rows between them.
List<TimelineRow> _entryRows(List<DayEntryView> entries, String zone) => [
  for (var i = 0; i < entries.length; i++) ...[
    if (i > 0) _gap(entries[i].startedAt - entries[i - 1].startedAt),
    _entryRow(entries[i], zone),
  ],
];

/// The pager's pages: every entry, with the gap after the one before it.
List<PagerEntry> pagerPages(DayView view, String zone) => [
  for (final (i, entry) in view.entries.indexed)
    PagerEntry(
      id: entry.id,
      time: clockTime(entry.startedAt, entry.tz.isEmpty ? zone : entry.tz),
      dateLabel: dayLabel(view.day),
      name: entry.name.label,
      note: entry.note ?? '',
      photos: photosOf(entry.photos),
      gapLabel: i == 0
          ? null
          : '${duration(entry.startedAt - view.entries[i - 1].startedAt)} '
                'after ${view.entries[i - 1].name.label.toLowerCase()}',
    ),
];

/// The next nudge today (the same rules the phone rings, lib/core/nudges.dart), or null.
int? nextNudgeAt(
  DayView view,
  String zone,
  int cutoffMinutes,
  int now, [
  NudgeTiming? timing,
]) {
  final closed = view.closed;
  return planNudges(
    NudgeInput(
      day: view.day,
      entries: view.entries,
      closed: closed == null
          ? null
          : ClosedDay(
              userId: '',
              day: view.day,
              closedAt: closed.closedAt,
              closedBy: closed.closedBy,
            ),
      tz: zone,
      cutoffMinutes: cutoffMinutes,
      now: now,
      timing: timing,
    ),
  ).nextAt;
}

/// A time a window opens, standing in as the next entry to name it.
class _At implements TimedEntry {
  const _At(this.startedAt, this.tz);

  @override
  String get id => '';
  @override
  final int startedAt;
  @override
  final String tz;
}

/// What the next window is called: the name a log at its opening would get. [day] is not empty.
EntryName nextWindowName(
  List<DayEntryView> day,
  EatingWindow window,
  String zone,
  int cutoffMinutes,
) {
  final tz = day.last.tz.isEmpty ? zone : day.last.tz;
  return nameEntries([...day, _At(window.opensAt, tz)], cutoffMinutes).last;
}

/// Today as the screen draws it. Entries in [onPhone] (waiting in the outbox) are marked on
/// their cards.
TodayView buildToday(
  DayView view,
  String zone,
  int cutoffMinutes,
  Clock clock, {
  NudgeTiming? timing,
  int? pendingCloseAt,
  Set<String> onPhone = const {},
}) {
  final today = _buildToday(
    view,
    zone,
    cutoffMinutes,
    clock,
    timing: timing,
    pendingCloseAt: pendingCloseAt,
  );
  if (onPhone.isEmpty) return today;
  return TodayView(
    dateLabel: today.dateLabel,
    headline: today.headline,
    countdown: today.countdown,
    sub: today.sub,
    showBed: today.showBed,
    pages: today.pages,
    rows: [
      for (final row in today.rows)
        row is EntryRow && onPhone.contains(row.id)
            ? row.sentFrom(onPhone: true)
            : row,
    ],
  );
}

TodayView _buildToday(
  DayView view,
  String zone,
  int cutoffMinutes,
  Clock clock, {
  NudgeTiming? timing,
  int? pendingCloseAt,
}) {
  final now = clock.now();
  final dateLabel = dayLabel(view.day);
  final pages = pagerPages(view, zone);
  final closed = effectiveClose(
    view,
    zone,
    clock,
    pendingCloseAt: pendingCloseAt,
  );
  final day = view.entries.where((e) => !e.duringTheNight).toList();
  final night = view.entries.where((e) => e.duringTheNight).toList();

  if (closed != null) {
    final last = day.lastOrNull;
    return TodayView(
      dateLabel: dateLabel,
      pages: pages,
      headline: 'Day closed',
      sub: 'Sleep well. A late snack still counts toward today.',
      rows: [
        ..._entryRows(day, zone),
        if (last != null) _gap(closed.closedAt - last.startedAt),
        MarkRow(
          at: closed.closedAt,
          time: clockTime(closed.closedAt, zone),
          label: 'Bed',
        ),
        for (final e in night) _entryRow(e, zone),
      ],
    );
  }

  if (day.isEmpty) {
    return TodayView(
      dateLabel: dateLabel,
      pages: pages,
      headline: 'Next: breakfast',
      sub: 'Your day starts with your first log.',
      rows: [
        NextRow(
          at: now,
          time: 'Now',
          name: 'Breakfast',
          note: 'whenever you’re ready',
          open: true,
        ),
      ],
    );
  }

  final last = day.last;
  final since = now - last.startedAt;
  final rows = [
    ..._entryRows(day, zone),
    LiveRow(minutes: since / minuteMs, label: '${duration(since)} so far'),
  ];

  if (canGoToBed(view.day, null, zone, cutoffMinutes, clock)) {
    return TodayView(
      dateLabel: dateLabel,
      pages: pages,
      headline: 'Winding down',
      sub: 'A small snack is welcome, or call it a day.',
      showBed: true,
      rows: rows,
    );
  }

  final window = nextWindowForDay(day, null, timing)!;
  final nextName = nextWindowName(day, window, zone, cutoffMinutes);
  final opens = clockTime(window.opensAt, zone);
  final closes = clockTime(window.closesAt, zone);

  final phase = countdown(window, clock);
  if (phase case BeforeWindow(:final msUntilOpen)) {
    // The nudge comes from the same rules the alarms ring (ADR 0022): the window's opening.
    final nudgeAt =
        nextNudgeAt(view, zone, cutoffMinutes, now, timing) ?? window.opensAt;
    return TodayView(
      dateLabel: dateLabel,
      pages: pages,
      headline: 'Next: ${shortName(nextName)}',
      countdown: (
        value: duration(msUntilOpen),
        around: clockTime(nudgeAt, zone),
      ),
      rows: [
        ...rows,
        NextRow(
          at: window.opensAt,
          time: '~$opens',
          name: nextName.label,
          note: 'around $opens to $closes',
          open: false,
        ),
      ],
    );
  }

  return TodayView(
    dateLabel: dateLabel,
    pages: pages,
    headline: '${capitalised(shortName(nextName))} time',
    sub: phase is InWindow
        ? 'Window’s open until about $closes. No rush.'
        : 'Whenever you’re ready. No rush.',
    rows: [
      ...rows,
      NextRow(
        at: now,
        time: 'Now',
        name: nextName.label,
        note: 'whenever you’re ready',
        open: true,
      ),
    ],
  );
}
