// Seam: Looking back's view model (lib/view/days.dart; unit: pure functions over day answers
// shaped like the Worker's). The same cases as the web's test/app-views.test.ts "Days".

import 'package:ankr/core/entry_rules.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/view/days.dart';
import 'package:ankr/view/format.dart';
import 'package:flutter_test/flutter_test.dart';

import 'today_test.dart' show cutoff, dayView, log, monday, zone;

void main() {
  initTimeZones();

  final sunday = dayView('2026-12-13', [
    (time: '2026-12-13T10:30', note: null, photos: 1),
    (time: '2026-12-13T14:15', note: null, photos: 1),
    (time: '2026-12-14T00:50', note: null, photos: 1),
  ]);
  final old = dayView('2026-12-01', [
    (time: '2026-12-01T09:00', note: null, photos: 1),
  ]);
  final breakfastAndLunch = dayView(monday, [
    log('2026-12-14T09:40', note: 'After the gym.'),
    log('2026-12-14T12:10', photos: 3),
  ]);
  final days = [old, sunday, breakfastAndLunch];

  test('lays out the last seven days, oldest first', () {
    final week = buildWeek(days, monday, zone, cutoff);
    expect(week.map((d) => d.day), [
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
      'Mon',
    ]);
    expect(week[5].hours, hasLength(3));
    expect(week[5].hours.last, closeTo(24 + 50 / 60, 1e-9));
    expect(week[0].hours, isEmpty);
  });

  test('summarises the week without scores', () {
    final summary = buildSummary(days, monday, zone, cutoff);
    expect(
      summary.averageGap,
      duration(((225 + 635 + 150) / 3 * minuteMs).round()),
    );
    expect(summary.rhythmNote, 'Your rhythm is 3 to 4 h.');
    expect(summary.firstLog, minuteAsClock(((630 + 580) / 2).round()));
    expect(summary.lastLog, (time: '12:50', period: 'am'));
    expect(summary.logsPerDay, '~3');
    expect(summary.dailyCounts, [0, 0, 0, 0, 0, 3, 2]);
  });

  test('states the rhythm from the saved timings', () {
    const timing = NudgeTiming(
      nudgeAfterMs: 2 * hourMs,
      softReminderMs: 5 * hourMs,
    );
    expect(
      buildSummary(days, monday, zone, cutoff, timing).rhythmNote,
      'Your rhythm is 2 to 5 h.',
    );
    const half = NudgeTiming(
      nudgeAfterMs: 150 * minuteMs,
      softReminderMs: 4 * hourMs,
    );
    expect(
      buildSummary(days, monday, zone, cutoff, half).rhythmNote,
      'Your rhythm is 2.5 to 4 h.',
    );
  });

  test('says nothing made up for an empty week', () {
    final summary = buildSummary(const [], monday, zone, cutoff);
    expect(summary.averageGap, '–');
    expect(summary.firstLog, (time: '–', period: ''));
    expect(summary.logsPerDay, '–');
    expect(summary.dailyCounts, everyElement(0));
  });

  test('places times on the 6 am to 2 am track', () {
    expect(trackShare(6), 0);
    expect(trackShare(16), 0.5);
    expect(trackShare(26), 1);
    expect(trackShare(3), 0, reason: 'before 6 am sits at the start');
    expect(trackShare(27), 1);
  });

  test('shows one strip per day, newest first, with plain labels and gaps', () {
    final strips = buildStrips(days, monday, zone, cutoff);
    expect(strips.map((s) => s.label), ['Today', 'Yesterday', 'Tue, Dec 1']);
    expect(strips[0].meta, '9:40 am · so far');
    expect(strips[0].gaps, 'Gap: 2h 30m');
    expect(strips[1].meta, '10:30 am to 12:50 am');
    expect(strips[1].gaps, 'Gaps: 3h 45m · 10h 35m');
    expect(strips[1].logs.last.hour, closeTo(24 + 50 / 60, 1e-9));
    expect(strips[2].gaps, 'One log');
    expect(strips[0].logs.map((l) => (l.time, l.name)), [
      ('9:40', 'Breakfast'),
      ('12:10', 'Lunch'),
    ]);
  });

  test('names days of this week, and dates before it', () {
    final wednesday = dayView('2026-12-09', [
      (time: '2026-12-09T09:00', note: null, photos: 1),
    ]);
    final lastMonday = dayView('2026-12-07', [
      (time: '2026-12-07T09:00', note: null, photos: 1),
    ]);
    expect(
      buildStrips(
        [wednesday, lastMonday],
        monday,
        zone,
        cutoff,
      ).map((s) => s.label),
      ['Wednesday', 'Mon, Dec 7'],
    );
  });

  test('opens an entry in the sheet with each photo’s time', () {
    final lunch = buildSheet(breakfastAndLunch.entries[1], zone);
    expect(lunch.title, 'Lunch');
    expect(lunch.meta, '12:10 · 3 photos, countdown from the first');
    expect(lunch.photos.map((p) => p.label), ['12:10', '+12 min', '+24 min']);
    final breakfast = buildSheet(breakfastAndLunch.entries[0], zone);
    expect(breakfast.meta, 'Logged at 9:40');
    expect(breakfast.note, 'After the gym.');
  });

  test('the day sheet pages through every photo of the day, in time order, '
      'opening on the tapped log', () {
    final sheet = buildDaySheet(
      dayView(monday, [
        log('2026-12-14T12:10', photos: 3),
        log('2026-12-14T09:40', note: 'After the gym.'),
        log('2026-12-14T16:00', photos: 0),
      ]),
      '$monday-e0', // the lunch: listed first, so the sheet has to sort
      zone,
    );
    expect(sheet.entries.map((e) => e.title), [
      'Breakfast',
      'Lunch',
      'Afternoon snack',
    ]);
    // One page per photo; a log without one still gets its plate.
    expect(sheet.pages.map((p) => (p.entry, p.photo.label)), [
      (0, '9:40'),
      (1, '12:10'),
      (1, '+12 min'),
      (1, '+24 min'),
      (2, '4:00'),
    ]);
    expect(sheet.start, 1);
  });
}
