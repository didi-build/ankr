// Seam: lib/view/routine_history.dart, pure: the days' runs and the routines in, Looking back's
// gym tiles, captions and trends out (ADR 0031, board screen 7).

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/routine_history.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show at, zone;
import '../support/any_time_runs.dart';

final routines = defaultRoutines.copyWith(
  commitments: [defaultRoutines.commitments.single.copyWith(days: everyDay)],
);

DayRun gym(
  String id,
  String day, {
  String? arrived,
  String? left,
  String? plannedLeave,
  bool skipped = false,
  String? plannedStart,
  List<(String, String, String, String)> tasks = const [],
}) => DayRun(
  id: id,
  day: day,
  updatedAt: 1,
  body: {
    'kind': 'commitment',
    'commitmentId': 'gym',
    'rangAt': at('${day}T08:00'),
    'snoozedMinutes': 0,
    'startedAt': at('${day}T08:01'),
    'arrivedAt': arrived == null ? null : at('${day}T$arrived'),
    'leftAt': ?(left == null ? null : at('${day}T$left')),
    'skipped': skipped,
    'tasks': [
      for (final (taskId, status, from, to) in tasks)
        {
          'taskId': taskId,
          'name': taskId,
          'plannedMinutes': defaultRoutines.commitments.single.tasks
              .firstWhere((t) => t.id == taskId)
              .minutes,
          'status': status,
          'startedAt': at('${day}T$from'),
          'at': at('${day}T$to'),
        },
    ],
    if (plannedStart != null)
      'plan': {
        'name': 'Gym',
        'startAt': at('${day}T$plannedStart'),
        'leaveAt': ?(plannedLeave == null ? null : at('${day}T$plannedLeave')),
        'tasks': [
          {'id': 'teeth', 'name': 'Brush my teeth', 'minutes': 3},
          {'id': 'water', 'name': 'Fill my water bottle', 'minutes': 2},
        ],
      },
  },
);

void main() {
  initTimeZones();

  test('a day: up time, and the gym as a tile with its caption and tasks', () {
    final history = buildRoutineHistory(
      [
        DayRun(
          id: 'w1',
          day: '2026-12-14',
          updatedAt: 1,
          body: {
            'kind': 'wake',
            'rangAt': at('2026-12-14T07:45'),
            'upAt': at('2026-12-14T07:52'),
          },
        ),
        gym(
          'r1',
          '2026-12-14',
          arrived: '08:28',
          tasks: [
            ('teeth', 'done', '08:01', '08:04'),
            ('water', 'skipped', '08:04', '08:04'),
          ],
        ),
      ],
      routines,
      zone,
    );
    final day = history['2026-12-14']!;
    expect(day.up, 'Up 7:52');
    final c = day.commitments.single;
    expect((c.time, c.count), ('8:28', '1/5'));
    expect(c.caption, 'Gym at 8:28 · 1 of 5 tasks');
    expect(c.hour, closeTo(8 + 28 / 60, 0.001));
    expect(c.arrival, 'At the gym 8:28');
    expect(c.tasks.map((t) => t.trailing).take(3), [
      '8:04',
      'skipped',
      '~5 min',
    ]);
  });

  test('headed out: at its own time, on time by when you left (ADR 0046)', () {
    DayRun run(String id, String day, String left, {String? leave}) =>
        gym(id, day, left: left, plannedStart: '08:30', plannedLeave: leave);
    final runs = [
      run('r1', '2026-12-12', '08:12', leave: '08:10'),
      run('r2', '2026-12-13', '08:08', leave: '08:10'),
      run('r3', '2026-12-14', '08:18'),
    ];
    final history = buildRoutineHistory(runs, routines, zone);
    (String, String?) of(String day) {
      final c = history[day]!.commitments.single;
      return (c.time, c.arrival);
    }

    expect(of('2026-12-13'), ('8:30', 'Headed out 8:08'));
    expect(of('2026-12-14'), ('8:30', 'Ready 8:18'));
    expect(buildCommitmentTrend(runs, routines, '2026-12-14', zone)!.onTime, [
      false,
      true,
      true,
    ]);
  });

  test('tasks are listed in the order they were done', () {
    final c = buildRoutineHistory(
      [
        gym(
          'r1',
          '2026-12-14',
          arrived: '08:24',
          tasks: [
            ('teeth', 'done', '07:57', '08:01'),
            ('clothes', 'done', '08:01', '08:03'),
            ('water', 'done', '07:55', '07:57'),
            ('bag', 'skipped', '08:03', '08:03'),
          ],
        ),
      ],
      routines,
      zone,
    )['2026-12-14']!.commitments.single;
    expect(c.tasks.map((t) => t.name), [
      'Fill my water bottle',
      'Brush my teeth',
      'Put on gym clothes',
      'Pack my gym bag',
      'Head out to the gym',
    ]);
  });

  test('a routine on its own counts a step added along the way', () {
    final run = byHand(
      of: 'routine',
      commitmentId: starterId,
      name: 'Getting ready',
      tasks: defaultRoutines.shared.single.tasks,
      timed: false,
      startedAt: '17:00',
      arrivedAt: '17:12',
      done: {'teeth': '17:03', 'clothes': '17:08', 'added-1': '17:12'},
    );
    final day = buildRoutineHistory([run], routines, zone)['2026-12-14']!;
    expect(day.commitments.single.count, '3/3');
  });

  test('changing the gym leaves past days and their lateness alone', () {
    final moved = routines.copyWith(
      commitments: [
        routines.commitments.single.copyWith(
          startMinutes: 6 * 60,
          endMinutes: 7 * 60,
        ),
      ],
    );
    final runs = [
      // Kept its plan: 8:20, two tasks.
      gym('late', '2026-12-14', arrived: '08:24', plannedStart: '08:20'),
      gym('early', '2026-12-13', arrived: '08:18', plannedStart: '08:20'),
      // From before plans were kept: rang 8:00 for 30 min of tasks and buffer, so 8:30.
      gym('old', '2026-12-12', arrived: '08:28'),
      gym('oldLate', '2026-12-11', arrived: '08:31'),
    ];
    final trend = buildCommitmentTrend(runs, moved, '2026-12-14', zone)!;
    expect(trend.onTime, [false, true, true, false]);
    final day = buildRoutineHistory(runs, moved, zone)['2026-12-14']!;
    expect(day.commitments.single.count, '0/2');
    // Even with the gym gone from My rhythm.
    final gone = buildRoutineHistory(
      runs,
      moved.copyWith(commitments: []),
      zone,
    )['2026-12-14']!;
    expect(gone.commitments.single.caption, 'Gym at 8:24 · 0 of 2 tasks');
  });

  test('a gym that did not happen is not on the week, said or not', () {
    List<CommitmentDay> shown(DayRun r) =>
        buildRoutineHistory([r], routines, zone)[r.day]!.commitments;
    expect(
      shown(gym('a', '2026-12-11', arrived: '08:36')).single.caption,
      'Gym at 8:36 · 0 of 5 tasks',
    );
    expect(shown(gym('b', '2026-12-10')), isEmpty);
    expect(shown(gym('c', '2026-12-09', skipped: true)), isEmpty);
  });

  test('a missed gym keeps the shared routine steps that were ticked', () {
    final c = buildRoutineHistory(
      [
        gym(
          'r1',
          '2026-12-14',
          tasks: [
            ('clothes', 'done', '08:01', '08:04'),
            ('teeth', 'done', '08:04', '08:07'),
            ('water', 'done', '08:07', '08:09'),
          ],
        ),
      ],
      routines,
      zone,
    )['2026-12-14']!.commitments.single;
    expect((c.name, c.count, c.time), ('Getting ready', '2/2', '8:07'));
    expect(c.caption, 'Getting ready · 2 of 2 tasks');
    expect(c.arrival, isNull);
    expect(c.tasks.map((t) => t.trailing), ['8:04', '8:07']);
  });

  test(
    'trends: on time this week, real task times, and the ~time to change',
    () {
      final trend = buildCommitmentTrend(
        [
          gym(
            'r1',
            '2026-12-14',
            arrived: '08:28',
            tasks: [
              ('teeth', 'done', '08:01', '08:04'),
              ('bag', 'done', '08:04', '08:12'),
            ],
          ),
          gym(
            'r0',
            '2026-12-11',
            arrived: '08:36',
            tasks: [('bag', 'done', '08:04', '08:14')],
          ),
          // Too long ago for this week, but its times still count.
          gym('old', '2026-12-01', arrived: '08:20'),
        ],
        routines,
        '2026-12-14',
        zone,
      )!;
      expect(trend.onTime, [false, true]);
      final bag = trend.tasks.firstWhere((t) => t.id == 'bag');
      expect((bag.planned, bag.real), (5, 9));
      expect(trend.tasks.firstWhere((t) => t.id == 'out').real, isNull);
      // 3 + 5 + 2 + 9 + 10: the real time where known, else the plan.
      expect(trend.realTotal, '~29 min');
      expect(trend.plannedTotal, 25);
      expect(trend.suggest?.id, 'bag');

      final changed = withTaskMinutes(routines, 'gym', 'bag', 9);
      expect(
        changed.commitments.single.tasks
            .firstWhere((t) => t.id == 'bag')
            .minutes,
        9,
      );
    },
  );

  group('trends: real times from every list', () {
    // A list of something else: each step's words, when it became current, and when it was ticked.
    DayRun other(
      String commitmentId,
      List<(String, String, String, String)> steps, {
      Map<String, Object?>? once,
    }) => DayRun(
      id: 'run-$commitmentId',
      day: '2026-12-13',
      updatedAt: 1,
      body: {
        'kind': 'commitment',
        'commitmentId': commitmentId,
        'rangAt': 0,
        'startedAt': at('2026-12-13T14:00'),
        'leftAt': at('2026-12-13T14:30'),
        'skipped': false,
        'tasks': [
          for (final (id, name, from, to) in steps)
            {
              'taskId': id,
              'name': name,
              'plannedMinutes': 3,
              'status': 'done',
              'startedAt': at('2026-12-13T$from'),
              'at': at('2026-12-13T$to'),
            },
        ],
        'once': ?once,
      },
    );
    CommitmentTrend trendOf(List<DayRun> runs) =>
        buildCommitmentTrend(runs, routines, '2026-12-14', zone)!;
    int? realOf(CommitmentTrend trend, String id) =>
        trend.tasks.firstWhere((t) => t.id == id).real;

    test('just once and "Get ready now" count, without touching on time', () {
      final trend = trendOf([
        gym(
          'r1',
          '2026-12-14',
          arrived: '08:28',
          tasks: [('teeth', 'done', '08:01', '08:03')],
        ),
        other('movie', [
          ('teeth', 'Brush my teeth', '14:00', '14:04'),
          ('own-1', 'fill my water bottle ', '14:04', '14:06'),
        ]),
        other(
          starterId,
          [('teeth', 'Brush my teeth', '14:00', '14:06')],
          once: {
            'of': 'routine',
            'timed': true,
            'endAt': at('2026-12-13T15:00'),
            'aim': 'ready',
          },
        ),
      ]);
      expect(realOf(trend, 'teeth'), 4);
      expect(realOf(trend, 'water'), 2);
      expect(trend.onTime, [true]);
    });

    test('the same step in other words is another step', () {
      final trend = trendOf([
        gym('r1', '2026-12-14', arrived: '08:28'),
        other('movie', [('clothes', 'Put on clothes', '14:00', '14:09')]),
      ]);
      expect(realOf(trend, 'clothes'), isNull);
    });

    test('a step ticked right after the one before it has no time', () {
      final trend = trendOf([
        gym(
          'r1',
          '2026-12-14',
          arrived: '08:28',
          tasks: [
            ('teeth', 'done', '08:01', '08:08'),
            ('clothes', 'done', '08:08', '08:08'),
          ],
        ),
      ]);
      expect(realOf(trend, 'clothes'), isNull);
      // 7, then the plan's 5 + 2 + 5 + 10.
      expect(trend.realTotal, '~29 min');
    });
  });

  test('trends: nothing without runs or routines', () {
    expect(
      buildCommitmentTrend(const [], routines, '2026-12-14', zone),
      isNull,
    );
    expect(
      buildCommitmentTrend([gym('r', '2026-12-14')], null, '2026-12-14', zone),
      isNull,
    );
  });

  test('a deleted gym leaves the week and the trends', () {
    final went = gym(
      'a',
      '2026-12-11',
      arrived: '08:36',
      tasks: [('teeth', 'done', '08:01', '08:09')],
    );
    final runs = [went.asDeleted(9)];
    expect(buildRoutineHistory(runs, routines, zone), isEmpty);
    expect(buildCommitmentTrend(runs, routines, '2026-12-14', zone), isNull);
  });

  group('at any time (ADR 0042)', () {
    final runs = [
      usualGym(skipped: true, done: {'teeth': '08:04', 'water': '08:09'}),
      byHand(
        startedAt: '16:58',
        arrivedAt: '17:24',
        done: {'clothes': '17:01', 'bag': '17:06', 'out': '17:14'},
      ),
    ];

    test('the morning’s steps and the evening’s gym each keep their time', () {
      final day = buildRoutineHistory(runs, routines, zone)['2026-12-14']!;
      final [early, late] = day.commitments;
      expect((early.time, early.caption), ('8:09', 'Getting ready · 2 steps'));
      expect(early.tasks.map((t) => t.trailing), ['8:04', '8:09']);
      expect((late.count, late.caption), ('5/5', 'Gym at 5:24 · 5 of 5 tasks'));
      expect(late.tasks.map((t) => t.trailing), ['5:01', '5:06', '5:14']);
      expect(late.note, '2 steps done this morning');
    });

    test('logged with only its time, it counts nothing', () {
      final went = byHand(arrivedAt: '17:24', tasks: const [], timed: false);
      final c = buildRoutineHistory(
        [went],
        routines,
        zone,
      )['2026-12-14']!.commitments.single;
      expect(
        (c.count, c.caption, c.arrival),
        ('', 'Gym at 5:24', 'At the gym 5:24'),
      );
    });
  });
}
