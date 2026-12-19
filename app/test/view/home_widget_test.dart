// Seam: the home screen widget's plan (lib/view/home_widget.dart; unit: a pure function, a fixed
// Clock, day answers shaped like the Worker's, the same fixtures as Today's tests). Proves the
// phases the widget walks through with the app closed say what Today says: the gap since the last
// log, the window opening in accent, the close (Going to bed, waiting or stored, or midnight) and
// the next day's "Breakfast is next" from the cutoff on.

import 'package:ankr/core/local_time.dart';
import 'package:ankr/view/home_widget.dart';
import 'package:flutter_test/flutter_test.dart';

import 'today_test.dart' show at, clockAt, cutoff, dayView, log, monday, zone;

List<Map<String, Object?>> phases(Map<String, Object?> plan) => [
  for (final p in plan['phases']! as List) p as Map<String, Object?>,
];

void main() {
  initTimeZones();

  test('before any log: Breakfast is next, all day', () {
    final plan = homeWidgetFor(
      dayView(monday, []),
      zone: zone,
      cutoffMinutes: cutoff,
      clock: clockAt('2026-12-14T08:00'),
    );
    expect(plan['type'], 'ankr.widget');
    expect(plan['version'], homeWidgetVersion);
    expect(plan['logs'], isEmpty);
    expect(phases(plan), [
      {
        'at': 0,
        'big': 'Breakfast',
        'tile': 'Next:\nbreakfast',
        'sub': 'is next',
        'bare': true,
      },
    ]);
  });

  test('between meals: the gap since lunch, then Snack time, midnight, the next day', () {
    final plan = homeWidgetFor(
      dayView(monday, [log('2026-12-14T09:40'), log('2026-12-14T12:10')]),
      zone: zone,
      cutoffMinutes: cutoff,
      clock: clockAt('2026-12-14T14:22'),
    );
    final lunch = at('2026-12-14T12:10');
    final midnight = at('2026-12-15T00:00');
    expect(plan['logs'], [at('2026-12-14T09:40'), lunch]);
    expect(phases(plan), [
      {'at': lunch, 'since': lunch, 'sub': 'since lunch'},
      {
        'at': at('2026-12-14T15:10'),
        'since': lunch,
        'sub': 'Snack time',
        'accent': true,
      },
      {
        'at': midnight,
        'big': 'Day closed',
        'tile': 'Day\nclosed',
        'sub': 'Back tomorrow',
        'ropeEnd': midnight,
      },
      {
        'at': at('2026-12-15T05:00'),
        'big': 'Breakfast',
        'tile': 'Next:\nbreakfast',
        'sub': 'is next',
        'bare': true,
      },
    ]);
  });

  test(
    'closed at bed: no window, the rope ends at bed, night logs left off',
    () {
      final plan = homeWidgetFor(
        dayView(monday, [
          log('2026-12-14T12:10'),
          log('2026-12-14T19:20'),
          log('2026-12-15T00:40'),
        ], closedAt: '2026-12-14T23:40'),
        zone: zone,
        cutoffMinutes: cutoff,
        clock: clockAt('2026-12-15T01:00'),
      );
      final bed = at('2026-12-14T23:40');
      expect(plan['logs'], [at('2026-12-14T12:10'), at('2026-12-14T19:20')]);
      expect(
        [for (final p in phases(plan)) p['at']],
        [at('2026-12-14T19:20'), bed, at('2026-12-15T05:00')],
      );
      expect(phases(plan)[1]['ropeEnd'], bed);
    },
  );

  test('a Going to bed still waiting to send closes the day already', () {
    final bed = at('2026-12-14T22:15');
    final plan = homeWidgetFor(
      dayView(monday, [log('2026-12-14T20:30')]),
      zone: zone,
      cutoffMinutes: cutoff,
      clock: clockAt('2026-12-14T22:20'),
      pendingCloseAt: bed,
    );
    expect(
      [for (final p in phases(plan)) p['at']],
      [at('2026-12-14T20:30'), bed, at('2026-12-15T05:00')],
    );
  });

  test('a window that would open after midnight never shows', () {
    final plan = homeWidgetFor(
      dayView(monday, [log('2026-12-14T22:30')]),
      zone: zone,
      cutoffMinutes: cutoff,
      clock: clockAt('2026-12-14T22:40'),
    );
    expect(phases(plan).where((p) => p['accent'] == true), isEmpty);
  });
}
