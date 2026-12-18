// Seam: Today's view model (lib/view/today.dart) and the formats it uses (unit: pure functions,
// a fixed Clock, day answers shaped like the Worker's). The same cases as the web's
// test/app-views.test.ts, so both apps say the same thing in each state of the day; plus a Going
// to bed that is still waiting to send, which only the app has.

import 'package:ankr/core/entry_rules.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/types.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/format.dart';
import 'package:ankr/view/photos.dart';
import 'package:ankr/view/today.dart';
import 'package:flutter_test/flutter_test.dart';

const zone = 'America/Toronto';
const cutoff = 300;
const monday = '2026-12-14';

/// A Toronto local time in December (UTC-5), "2026-12-14T12:10".
int at(String local) =>
    DateTime.parse('${local}Z').millisecondsSinceEpoch + 5 * hourMs;
Clock clockAt(String local) => FixedClock(at(local));

class _Stored implements TimedEntry {
  _Stored(this.id, this.startedAt, this.note, this.photos);

  @override
  final String id;
  @override
  final int startedAt;
  @override
  String get tz => zone;
  final String? note;
  final int photos;
}

/// A day answer as the Worker builds it, from Toronto times on [day].
DayView dayView(
  String day,
  List<({String time, String? note, int photos})> entries, {
  String? closedAt,
}) {
  final stored = [
    for (final (i, e) in entries.indexed)
      _Stored('$day-e$i', at(e.time), e.note, e.photos),
  ];
  final closed = closedAt == null
      ? null
      : ClosedDay(
          userId: 'u',
          day: day,
          closedAt: at(closedAt),
          closedBy: ClosedBy.bed,
        );
  return DayView(
    day: day,
    closed: closed == null
        ? null
        : (closedAt: closed.closedAt, closedBy: closed.closedBy),
    entries: [
      for (final item in describeDay(stored, closed, cutoff))
        DayEntryView(
          id: item.entry.id,
          startedAt: item.entry.startedAt,
          tz: zone,
          day: day,
          note: item.entry.note,
          createdAt: item.entry.startedAt,
          name: item.name,
          gapMs: item.gapMs,
          duringTheNight: item.duringTheNight,
          photos: [
            for (var k = 0; k < item.entry.photos; k++)
              PhotoView(
                id: '${item.entry.id}-p$k',
                entryId: item.entry.id,
                takenAt: item.entry.startedAt + k * 12 * minuteMs,
                position: k,
                width: 1600,
                height: 1200,
                uploadedAt: k == 0 ? item.entry.startedAt : null,
                url: k == 0 ? '/api/photos/${item.entry.id}-p$k' : null,
              ),
          ],
        ),
    ],
  );
}

({String time, String? note, int photos}) log(
  String time, {
  String? note,
  int photos = 1,
}) => (time: time, note: note, photos: photos);

List<Type> kinds(TodayView view) => [for (final r in view.rows) r.runtimeType];

void main() {
  initTimeZones();

  final breakfastAndLunch = dayView(monday, [
    log('2026-12-14T09:40', note: 'After the gym.'),
    log('2026-12-14T12:10', photos: 3),
  ]);

  test('writes times, durations and days the way the screens do', () {
    expect(clockTime(at('2026-12-14T12:10'), zone), '12:10');
    expect(clockTime(at('2026-12-14T00:05'), zone), '12:05');
    expect(duration(48 * minuteMs + 59000), '48 min');
    expect(duration(150 * minuteMs), '2h 30m');
    expect(duration(4 * hourMs), '4h');
    expect(duration(-5), '0 min');
    expect(dayLabel(monday), 'Monday, Dec 14');
    expect(shortDayLabel(monday), 'Mon, Dec 14');
    expect(minuteAsClock(1500), (time: '1:00', period: 'am'));
    expect(minuteAsClock(21 * 60), (time: '9:00', period: 'pm'));
  });

  test('before any log: the next step is breakfast, whenever ready', () {
    final view = buildToday(
      dayView(monday, []),
      zone,
      cutoff,
      clockAt('2026-12-14T08:00'),
    );
    expect(view.headline, 'Next: breakfast');
    expect(view.dateLabel, 'Monday, Dec 14');
    expect(view.rows, hasLength(1));
    expect((view.rows.single as NextRow).open, isTrue);
  });

  test('marks the entries still waiting on the phone', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-14T14:22'),
      onPhone: {(breakfastAndLunch.entries.last.id)},
    );
    final cards = view.rows.whereType<EntryRow>().toList();
    expect(cards.map((c) => c.onPhone), [false, true]);
    expect(cards.last.name, 'Lunch');
  });

  test('between meals: counts down to the window 3 h after the last log', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-14T14:22'),
    );
    expect(view.headline, 'Next: snack');
    expect(view.countdown, (value: '48 min', around: '3:10'));
    expect(kinds(view), [EntryRow, GapRow, EntryRow, LiveRow, NextRow]);
    final gap = view.rows[1] as GapRow;
    expect((gap.minutes, gap.label), (150, '2h 30m'));
    expect((view.rows[3] as LiveRow).label, '2h 12m so far');
    final next = view.rows[4] as NextRow;
    expect(
      (next.time, next.name, next.note, next.open),
      ('~3:10', 'Afternoon snack', 'around 3:10 to 4:10', false),
    );
    final lunch = view.rows[2] as EntryRow;
    expect(lunch.name, 'Lunch');
    expect(lunch.photos.map((p) => p.url), [
      '/api/photos/2026-12-14-e1-p0',
      null,
      null,
    ]);
    expect((view.rows[0] as EntryRow).note, 'After the gym.');
  });

  test(
    'counts down with the timings saved in Settings › Nudges (ADR 0027)',
    () {
      final view = buildToday(
        breakfastAndLunch,
        zone,
        cutoff,
        clockAt('2026-12-14T13:22'),
        timing: const NudgeTiming(
          nudgeAfterMs: 2 * hourMs,
          softReminderMs: 3 * hourMs,
        ),
      );
      expect(view.countdown, (value: '48 min', around: '2:10'));
      final next = view.rows.last as NextRow;
      expect((next.time, next.note), ('~2:10', 'around 2:10 to 3:10'));
    },
  );

  test('in the window: invites, never warns', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-14T15:15'),
    );
    expect(view.headline, 'Snack time');
    expect(view.sub, 'Window’s open until about 4:10. No rush.');
    final next = view.rows.last as NextRow;
    expect((next.time, next.open), ('Now', true));
  });

  test('after the window: still gentle, nothing is missed', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-14T17:00'),
    );
    expect(view.headline, 'Snack time');
    expect(view.sub, 'Whenever you’re ready. No rush.');
  });

  test('names the next meal when the window falls in a meal window', () {
    final view = buildToday(
      dayView(monday, [log('2026-12-14T08:30')]),
      zone,
      cutoff,
      clockAt('2026-12-14T10:00'),
    );
    expect(view.headline, 'Next: lunch');
  });

  test('from 9 PM: offers Going to bed', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-14T21:30'),
    );
    expect(view.headline, 'Winding down');
    expect(view.showBed, isTrue);
    expect(view.rows.last, isA<LiveRow>());
  });

  test('closed: the bed marker, then night logs under it', () {
    final closed = dayView(monday, [
      log('2026-12-14T12:10'),
      log('2026-12-14T19:20'),
      log('2026-12-15T00:40'),
    ], closedAt: '2026-12-14T23:40');
    final view = buildToday(closed, zone, cutoff, clockAt('2026-12-15T01:00'));
    expect(view.headline, 'Day closed');
    expect(kinds(view), [
      EntryRow,
      GapRow,
      EntryRow,
      GapRow,
      MarkRow,
      EntryRow,
    ]);
    expect((view.rows[3] as GapRow).label, '4h 20m');
    final mark = view.rows[4] as MarkRow;
    expect((mark.time, mark.label), ('11:40', 'Bed'));
  });

  test('closes itself at midnight when Going to bed was never tapped', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-15T00:30'),
    );
    expect(view.headline, 'Day closed');
    final mark = view.rows.last as MarkRow;
    expect((mark.time, mark.label), ('12:00', 'Bed'));
  });

  test('keeps a plate placeholder for an entry whose photo never started uploading', () {
    final view = dayView(monday, [log('2026-12-14T09:40', photos: 0)]);
    final today = buildToday(view, zone, cutoff, clockAt('2026-12-14T10:00'));
    expect((today.rows.first as EntryRow).photos, [const PhotoLook()]);
  });

  test('pages every entry with the gap after the one before', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-14T14:22'),
    );
    expect(
      [for (final p in view.pages) (p.name, p.gapLabel)],
      [('Breakfast', null), ('Lunch', '2h 30m after breakfast')],
    );
    expect(view.pages.last.photos.map((p) => p.tone), [1, 2, 3]);
  });

  test('a Going to bed still waiting to send closes the day at once', () {
    final view = buildToday(
      breakfastAndLunch,
      zone,
      cutoff,
      clockAt('2026-12-14T22:05'),
      pendingCloseAt: at('2026-12-14T22:00'),
    );
    expect(view.headline, 'Day closed');
    expect(view.showBed, isFalse);
    final mark = view.rows.last as MarkRow;
    expect((mark.time, mark.label), ('10:00', 'Bed'));
  });
}
