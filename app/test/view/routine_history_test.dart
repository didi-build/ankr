// Seam: lib/view/routine_history.dart, pure: the days' runs and the routines in, Looking back's
// gym tiles, captions and trends out (ADR 0031, board screen 7).

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/routine_history.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show at, zone;

final routines = defaultRoutines.copyWith(
  commitments: [defaultRoutines.commitments.single.copyWith(days: everyDay)],
);

DayRun gym(
  String id,
  String day, {
  String? arrived,
  bool skipped = false,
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
    'skipped': skipped,
    'tasks': [
      for (final (taskId, status, from, to) in tasks)
        {
          'taskId': taskId,
          'name': taskId,
          'plannedMinutes': 1,
          'status': status,
          'startedAt': at('${day}T$from'),
          'at': at('${day}T$to'),
        },
    ],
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
    expect((c.time, c.count, c.onTime), ('8:28', '1/5', true));
    expect(c.caption, 'Gym at 8:28 · 2 min early · 1 of 5 tasks');
    expect(c.hour, closeTo(8 + 28 / 60, 0.001));
    expect(c.arrival, 'At the gym 8:28');
    expect(c.tasks.map((t) => t.trailing).take(3), [
      '8:04',
      '~5 min',
      'skipped',
    ]);
  });

  test('late, not checked in, and no gym', () {
    String caption(DayRun r) => buildRoutineHistory(
      [r],
      routines,
      zone,
    )[r.day]!.commitments.single.caption;
    expect(
      caption(gym('a', '2026-12-11', arrived: '08:36')),
      'Gym at 8:36 · 6 min late · 0 of 5 tasks',
    );
    expect(
      caption(gym('b', '2026-12-10')),
      'Gym · not checked in · 0 of 5 tasks',
    );
    expect(
      caption(gym('c', '2026-12-09', skipped: true)),
      'No gym · 0 of 5 tasks',
    );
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
}
