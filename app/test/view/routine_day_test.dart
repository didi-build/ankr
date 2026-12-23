// Seam: lib/view/routine_day.dart, pure: routines + the day's runs + the clock in, Today's
// routine rows and get-ready headline out (ADR 0031, board screen 5).

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/routine_day.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show at, zone;

const monday = '2026-12-14';

/// Wake at 7:45 and the gym (8:30, rings 8:00) every day.
final routines = defaultRoutines.copyWith(
  wake: defaultRoutines.wake.copyWith(on: true),
  commitments: [defaultRoutines.commitments.single.copyWith(days: everyDay)],
);

DayRun wake({String? upAt, int updatedAt = 0}) => DayRun(
  id: 'w1',
  day: monday,
  updatedAt: updatedAt,
  body: {
    'kind': 'wake',
    'rangAt': at('2026-12-14T07:45'),
    'snoozes': 0,
    'upAt': upAt == null ? null : at('2026-12-14T$upAt'),
    'stillUpAt': null,
    'rangAgain': false,
  },
);

DayRun gym({
  String? startedAt,
  String? arrivedAt,
  bool skipped = false,
  Map<String, String> done = const {},
  Map<String, String> skippedTasks = const {},
}) => DayRun(
  id: 'r1',
  day: monday,
  updatedAt: 1,
  body: {
    'kind': 'commitment',
    'commitmentId': 'gym',
    'rangAt': at('2026-12-14T08:00'),
    'snoozedMinutes': 0,
    'startedAt': startedAt == null ? null : at('2026-12-14T$startedAt'),
    'arrivedAt': arrivedAt == null ? null : at('2026-12-14T$arrivedAt'),
    'skipped': skipped,
    'tasks': [
      for (final MapEntry(:key, :value) in done.entries)
        {
          'taskId': key,
          'name': key,
          'plannedMinutes': 1,
          'status': 'done',
          'startedAt': null,
          'at': at('2026-12-14T$value'),
        },
      for (final MapEntry(:key, :value) in skippedTasks.entries)
        {
          'taskId': key,
          'name': key,
          'plannedMinutes': 1,
          'status': 'skipped',
          'startedAt': null,
          'at': at('2026-12-14T$value'),
        },
    ],
  },
);

RoutineDay build(List<DayRun> runs, String now, {Routines? r}) =>
    buildRoutineDay(
      routines: r ?? routines,
      day: monday,
      runs: runs,
      zone: zone,
      now: at('2026-12-14T$now'),
    );

void main() {
  initTimeZones();

  test('nothing known or nothing on today: no rows', () {
    expect(
      buildRoutineDay(
        routines: null,
        day: monday,
        runs: const [],
        zone: zone,
        now: 0,
      ).isEmpty,
      isTrue,
    );
    expect(build(const [], '07:00', r: defaultRoutines).isEmpty, isTrue);
  });

  test('before anything rings: the plan, wake then get ready then the gym', () {
    final day = build(const [], '07:00');
    expect(day.rows.map((r) => r.time), ['7:45', '8:00', '8:30']);
    final up = day.rows[0] as WakeRow;
    expect((up.line, up.up), ('Wake alarm', false));
    final ready = day.rows[1] as ReadyBlock;
    expect(
      (ready.title, ready.status, ready.active),
      ('Get ready for gym', '~25 min', false),
    );
    expect(ready.tasks.map((t) => t.trailing), [
      '~3 min',
      '~5 min',
      '~2 min',
      '~5 min',
      '~10 min',
    ]);
    expect((day.rows[2] as CommitmentRow).line, '8:30 to 9:30 · commitment');
    expect(day.head, isNull);
  });

  test('the wake alarm: rang, then up', () {
    expect(
      (build([wake()], '07:50').rows[0] as WakeRow).line,
      'Wake alarm · rang 7:45',
    );
    final up = build([wake(upAt: '07:52')], '07:55').rows[0] as WakeRow;
    expect((up.line, up.up), ('Wake alarm · up at 7:52', true));
  });

  test('the checklist running: progress, done times, and the headline', () {
    final day = build([
      gym(startedAt: '08:01', done: {'teeth': '08:03', 'clothes': '08:07'}),
    ], '08:08');
    final ready = day.rows[1] as ReadyBlock;
    expect(
      (ready.status, ready.progress, ready.active, ready.runId),
      ('2 of 5', 0.4, true, 'r1'),
    );
    expect(ready.tasks.take(3).map((t) => (t.trailing, t.done)), [
      ('8:03', true),
      ('8:07', true),
      ('~2 min', false),
    ]);
    expect(day.head?.headline, '22 min until gym');
    expect(day.head?.sub, '2 of 5 ready · 5 min ahead');
  });

  test('behind, and late: the headline says so', () {
    final behind = build([gym(startedAt: '08:01')], '08:20');
    expect(behind.head?.sub, '0 of 5 ready · 15 min behind');
    final late = build([gym(startedAt: '08:01')], '08:34');
    expect(late.head?.headline, '4 min late for gym');
  });

  test('left unfinished: over with the gym, and it says no more than that', () {
    final runs = [
      gym(startedAt: '08:01', done: {'teeth': '08:03'}),
    ];
    expect((build(runs, '09:29').rows[1] as ReadyBlock).active, isTrue);
    final day = build(runs, '09:30');
    final ready = day.rows[1] as ReadyBlock;
    expect(
      (ready.status, ready.active, ready.progress, ready.runId),
      ('1 of 5', false, null, null),
    );
    expect((day.rows[2] as CommitmentRow).line, '8:30 to 9:30 · commitment');
    expect(day.head, isNull);
  });

  test('rang but not started yet: no headline', () {
    final day = build([gym()], '08:02');
    expect((day.rows[1] as ReadyBlock).status, 'Rang 8:00');
    expect(day.head, isNull);
  });

  test(
    'arrived: ready, never early or late, and the headline goes back to food',
    () {
      final early = build([
        gym(startedAt: '08:01', arrivedAt: '08:28', done: {'teeth': '08:03'}),
      ], '08:40');
      final ready = early.rows[1] as ReadyBlock;
      expect(
        (ready.title, ready.status, ready.finished),
        ('Ready for gym', '1 of 5', true),
      );
      expect((early.rows[2] as CommitmentRow).line, 'Arrived 8:28');
      expect(early.head, isNull);

      final late = build([
        gym(startedAt: '08:01', arrivedAt: '08:34'),
      ], '08:40');
      expect((late.rows[1] as ReadyBlock).status, '0 of 5');
      expect((late.rows[2] as CommitmentRow).line, 'Arrived 8:34');
    },
  );

  test('no gym today, and a skipped task', () {
    final day = build([
      gym(startedAt: '08:01', skipped: true, skippedTasks: {'bag': '08:05'}),
    ], '08:10');
    expect((day.rows[1] as ReadyBlock).status, '0 of 5 · not today');
    expect((day.rows[1] as ReadyBlock).tasks[3].trailing, 'skipped');
    expect((day.rows[2] as CommitmentRow).line, 'Not today');
  });

  test('runsOfDay keeps the newest copy of each run of the day', () {
    final runs = runsOfDay(monday, [
      wake(updatedAt: 5),
      wake(upAt: '07:52', updatedAt: 9),
      wake(updatedAt: 7),
      DayRun(id: 'x', day: '2026-12-13', updatedAt: 1, body: const {}),
    ]);
    expect(runs.single.updatedAt, 9);
  });
}
