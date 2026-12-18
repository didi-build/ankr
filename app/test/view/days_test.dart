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
}
