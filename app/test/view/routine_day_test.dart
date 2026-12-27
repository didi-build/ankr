// Seam: lib/view/routine_day.dart, pure: routines + the day's runs + the clock in, Today's
// routine rows and get-ready headline out (ADR 0031, board screen 5).

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/routine_day.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show at, zone;
import '../support/any_time_runs.dart';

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

  test('no arrival by the end of the gym: it leaves the day', () {
    for (final runs in [
      [gym(startedAt: '08:01')],
      [gym()],
      const <DayRun>[],
    ]) {
      expect(build(runs, '09:29').rows.map((r) => r.time), hasLength(3));
      final day = build(runs, '09:30');
      expect(day.rows.single, isA<WakeRow>());
      expect(day.head, isNull);
    }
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

  test('ready with no trip, after the time was moved (ADR 0046)', () {
    final run = gym(startedAt: '08:01');
    DayRun moved({String? leftAt}) => DayRun(
      id: run.id,
      day: run.day,
      updatedAt: 1,
      body: {
        ...run.body,
        'leftAt': ?(leftAt == null ? null : at('2026-12-14T$leftAt')),
        'plan': {
          'name': 'Gym',
          'startAt': at('2026-12-14T10:00'),
          'tasks': <Object>[],
        },
      },
    );
    final open = build([moved()], '09:40');
    expect(open.head?.headline, '20 min until gym');
    final going = open.rows.last as CommitmentRow;
    expect((going.time, going.line), ('10:00', '10:00 to 11:00 · commitment'));
    final gone = build([moved(leftAt: '09:45')], '09:50');
    expect(gone.head, isNull);
    expect((gone.rows.last as CommitmentRow).line, 'Ready 9:45');
    expect((gone.rows[1] as ReadyBlock).title, 'Ready for gym');
  });

  test('not today: the gym leaves the day at once', () {
    final day = build([gym(startedAt: '08:01', skipped: true)], '08:10');
    expect(day.rows.single, isA<WakeRow>());
    expect(day.head, isNull);
  });

  test(
    'not today keeps what was ticked of the shared routine, not the gym',
    () {
      // Getting ready is teeth and clothes; water is the gym's own.
      final run = gym(
        startedAt: '08:01',
        skipped: true,
        done: {'teeth': '08:03', 'water': '08:05'},
        skippedTasks: {'clothes': '08:06'},
      );
      final day = build([run], '08:10');
      expect(day.rows, hasLength(2));
      final ready = day.rows[1] as ReadyBlock;
      expect(
        (ready.title, ready.status, ready.finished, ready.active, ready.runId),
        ('Getting ready', '1 of 2', true, false, null),
      );
      expect(ready.tasks.map((t) => (t.name, t.trailing)), [
        ('Brush my teeth', '8:03'),
      ]);
      expect(day.head, isNull);

      final onlyGyms = gym(
        startedAt: '08:01',
        skipped: true,
        done: {'water': '08:05'},
      );
      expect(build([onlyGyms], '08:10').rows.single, isA<WakeRow>());
    },
  );

  test('a skipped task says so', () {
    final day = build([
      gym(startedAt: '08:01', skippedTasks: {'bag': '08:05'}),
    ], '08:10');
    expect((day.rows[1] as ReadyBlock).tasks[3].trailing, 'skipped');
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

  test('a deleted copy of a run wins over a newer one', () {
    final up = wake(upAt: '07:52', updatedAt: 9);
    for (final runs in [
      [up.asDeleted(5), up],
      [up, up.asDeleted(5)],
    ]) {
      expect(runsOfDay(monday, runs).single.deleted, isTrue);
    }
  });

  test('a deleted wake-up or gym takes its rows off the day, plan too', () {
    final up = wake(upAt: '07:52');
    final there = gym(startedAt: '08:01', arrivedAt: '08:28');
    final before = build([up, there], '09:00');
    expect(before.rows, hasLength(3));
    expect((before.rows[0] as WakeRow).run, same(up));
    expect((before.rows[1] as ReadyBlock).run, same(there));

    expect(build([up.asDeleted(1), there], '09:00').rows, hasLength(2));
    final noGym = build([up, there.asDeleted(1)], '09:00');
    expect(noGym.rows.single, isA<WakeRow>());
  });

  test('only what happened can be deleted, not a plan or a running list', () {
    final day = build([wake(), gym(startedAt: '08:01')], '08:10');
    expect((day.rows[0] as WakeRow).run, isNull);
    expect((day.rows[1] as ReadyBlock).run, isNull);
  });

  group('at any time (ADR 0042)', () {
    final prep = defaultRoutines.shared.single;

    /// Each row but the wake-up: its time, title, status or line, and its steps with their times.
    List<String> shown(List<DayRun> runs, String now) => [
      for (final r in build(runs, now).rows)
        if (r is ReadyBlock)
          [
            r.time,
            r.title,
            r.status,
            for (final t in r.tasks) '${t.name} ${t.trailing}',
            ?r.note,
          ].join(' | ')
        else if (r is CommitmentRow)
          '${r.time} | ${r.name} | ${r.line}',
    ];

    final missed = usualGym(
      skipped: true,
      done: {'teeth': '08:04', 'water': '08:09'},
    );

    test('two steps in the morning, the gym in the evening: each is at the '
        'time it was done', () {
      final runs = [
        missed,
        byHand(
          startedAt: '16:58',
          arrivedAt: '17:24',
          done: {'clothes': '17:01', 'bag': '17:06', 'out': '17:14'},
        ),
      ];
      expect(shown(runs, '17:40'), [
        '8:00 | Getting ready | 2 steps | Brush my teeth 8:04 | Fill my water bottle 8:09',
        '4:58 | Ready for gym | 3 steps | Put on gym clothes 5:01 | Pack my gym bag 5:06 | Head out to the gym 5:14 | 2 steps done this morning',
        '5:24 | Gym | Arrived 5:24 · 5 of 5 ready',
      ]);
    });

    test('set for later: the steps left before it, and today only', () {
      final rows = build([missed, byHand()], '12:00').rows;
      final ready = rows.whereType<ReadyBlock>().last;
      expect((ready.time, ready.status), ('5:05', '~20 min left'));
      final gym = rows.last as CommitmentRow;
      expect((gym.time, gym.line), ('5:30', 'Today only · alarm at 5:05'));
      expect(gym.planned?.id, 'hand');
    });

    test('set for later and never started leaves the day', () {
      expect(shown([byHand()], '18:40'), isEmpty);
    });

    test('a list with no set time says nothing about early or late', () {
      final day = build([
        byHand(timed: false, startAt: '16:58', startedAt: '16:58'),
      ], '17:10');
      expect(day.head?.headline, 'Off to the gym');
      expect(day.head?.sub, '0 of 5 ready');
    });

    test('getting ready on its own, with no gym', () {
      expect(
        shown([
          byHand(
            of: 'routine',
            commitmentId: prep.id,
            name: prep.name,
            tasks: prep.tasks,
            timed: false,
            startAt: '10:00',
            endAt: '14:00',
            startedAt: '10:00',
            arrivedAt: '10:09',
            done: {'teeth': '10:04', 'clothes': '10:09'},
          ),
        ], '12:00'),
        [
          '10:00 | Getting ready | 2 steps | Brush my teeth 10:04 | Put on clothes 10:09',
        ],
      );
    });

    test('something else is only its name and time', () {
      expect(
        shown([
          byHand(
            of: 'other',
            commitmentId: 'x',
            name: 'Dentist',
            tasks: const [],
            timed: false,
            startAt: '13:00',
            endAt: '13:00',
            arrivedAt: '13:00',
          ),
        ], '14:00').last,
        startsWith('1:00 | Dentist | '),
      );
    });
  });

  group('against a time, right away (ADR 0044)', () {
    final prep = defaultRoutines.shared.single;

    DayRun rush({
      String aim = 'ready',
      String? leftAt,
      String? arrivedAt,
      bool skipped = false,
      Map<String, String> done = const {'teeth': '14:03'},
    }) => byHand(
      of: 'routine',
      commitmentId: prep.id,
      name: prep.name,
      tasks: prep.tasks,
      startAt: '14:30',
      endAt: '15:30',
      startedAt: '14:00',
      aim: aim,
      leaveAt: aim == 'there' ? '14:15' : null,
      leftAt: leftAt,
      arrivedAt: arrivedAt,
      skipped: skipped,
      done: done,
    );

    test('while it runs: one block, and the minutes on top', () {
      final day = build([rush()], '14:05');
      final block = day.rows.whereType<ReadyBlock>().last;
      expect((block.title, block.active), ('Getting ready', true));
      expect(
        day.rows.whereType<CommitmentRow>().where((r) => r.id == 'hand'),
        isEmpty,
      );
      expect(day.head?.headline, '25 min left to get ready');
      expect(build([rush()], '14:31').head?.headline, 'Time to be ready');
    });

    test('with somewhere to be: until leaving, and then it is over', () {
      expect(
        build([rush(aim: 'there')], '14:05').head?.headline,
        '10 min until you leave',
      );
      expect(
        build([rush(aim: 'there', leftAt: '14:12')], '14:20').head,
        isNull,
      );
    });

    /// The rows it leaves on the day.
    List<String> left(DayRun run) => [
      for (final r in build([run], '15:00').rows)
        if (r is ReadyBlock && r.id == 'hand')
          '${r.time} | ${r.title} | ${r.status}'
        else if (r is CommitmentRow && r.id == 'hand')
          '${r.time} | ${r.name} | ${r.line}',
    ];

    test('once ready or there: the steps, then when, and nothing on late', () {
      expect(left(rush(arrivedAt: '14:28')), [
        '2:00 | Getting ready | 1 step',
        '2:28 | Ready | 2 min early',
      ]);
      expect(
        left(rush(aim: 'there', leftAt: '14:12', arrivedAt: '14:33')).last,
        '2:33 | Got there | Left 2:12 · For 2:30',
      );
    });

    test('headed out: when, and what for', () {
      expect(
        left(rush(aim: 'there', leftAt: '14:12')).last,
        '2:12 | Headed out | 3 min early · To be there by 2:30',
      );
      expect(
        left(rush(aim: 'there', leftAt: '14:18')).last,
        '2:18 | Headed out | To be there by 2:30',
      );
    });

    test('with nothing ticked, the time is what can be deleted', () {
      final rows = build([
        rush(arrivedAt: '14:28', done: const {}),
      ], '15:00').rows.whereType<CommitmentRow>();
      expect(rows.where((r) => r.id == 'hand').single.run?.id, 'hand');
    });

    test('left for now: only the steps done stay', () {
      expect(left(rush(skipped: true)), ['2:00 | Getting ready | 1 step']);
    });
  });

  group('just once (ADR 0043)', () {
    final r = routines.copyWith(
      wake: defaultRoutines.wake,
      commitments: [movie(date: monday)],
    );

    test('the steps, when to head out, then where', () {
      final day = build(const [], '12:00', r: r);
      expect(day.rows.map((x) => x.time), ['2:12', '2:25', '3:00']);
      final out = day.rows[1] as HeadOutRow;
      expect((out.line, out.left), ('30 min trip', false));
      final there = day.rows[2] as CommitmentRow;
      expect(there.line, 'Just once · alarm at 2:12');
      expect(there.edits, isTrue);
    });

    test('the headline counts down to leaving, then it is food again', () {
      String? head(List<DayRun> runs, String now) =>
          build(runs, now, r: r).head?.headline;
      expect(head([movieRun()], '14:15'), '10 min until you leave');
      expect(head([movieRun()], '14:26'), 'Time to leave');
      final way = build([movieRun(leftAt: '14:24')], '14:40', r: r);
      expect(way.head, isNull, reason: 'heading out ended the list');
      final out = way.rows.whereType<HeadOutRow>().single;
      expect((out.time, out.left), ('2:24', true));
    });

    test('arrived, on a day from before ADR 0046: it stays on the day', () {
      final day = build(
        [movieRun(leftAt: '14:24', arrivedAt: '14:53')],
        '15:10',
        r: r,
      );
      expect(day.head, isNull);
      expect(day.rows.whereType<CommitmentRow>().single.line, 'Arrived 2:53');
    });

    test('tomorrow’s shows from the evening before', () {
      final tomorrow = r.copyWith(commitments: [movie()]);
      expect(build(const [], '16:59', r: tomorrow).tomorrow, isEmpty);
      final next = build(const [], '17:00', r: tomorrow).tomorrow.single;
      expect(
        (next.title, next.line),
        ('Movie at 3:00', 'Alarm 2:12 · head out 2:25'),
      );
    });

    test('a gym it skips leaves the day', () {
      final day = build(
        const [],
        '07:00',
        r: routines.copyWith(
          commitments: [
            ...routines.commitments,
            movie(date: monday, skips: ['gym']),
          ],
        ),
      );
      expect(day.rows.whereType<CommitmentRow>().map((x) => x.name), ['Movie']);
    });
  });
}
