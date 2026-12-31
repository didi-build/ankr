// Unit seam: the routine alarm plan (lib/alarms/routine_plan.dart), the JSON the phone arms the
// wake and commitment alarms from. The ring-time and day rules themselves are checked against the
// TypeScript in test/core_cases_test.dart; this proves they become the right instants, only in
// the future, soonest first, with what each alarm screen shows.

import 'package:ankr/alarms/routine_plan.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';

const zone = 'America/Toronto';

/// A Toronto local time in December (UTC-5).
int at(String local) =>
    DateTime.parse('${local}Z').millisecondsSinceEpoch + 5 * 3600000;

void main() {
  initTimeZones();

  // Wake at 7:45 every day; the gym (8:30, rings 8:00) on Monday, Wednesday and Friday.
  final routines = defaultRoutines.copyWith(
    wake: defaultRoutines.wake.copyWith(on: true),
    commitments: [defaultRoutines.commitments.single.copyWith(days: 0x15)],
  );

  List<Map<String, Object?>> alarms(Map<String, Object?> plan) =>
      (plan['alarms']! as List).cast<Map<String, Object?>>();

  test('plans the week from now, soonest first, only alarms still to come', () {
    // Monday 2026-12-14, 7:50: the wake alarm has rung, the gym alarm hasn't.
    final plan = routinePlanFor(
      routines,
      zone: zone,
      now: at('2026-12-14T07:50'),
    );
    expect(plan['type'], 'ankr.routines');
    expect(plan['snoozes'], [9, 7, 5, 3]);
    final list = alarms(plan);
    expect(list.first, {
      'kind': 'commitment',
      'id': 'gym',
      'name': 'Gym',
      'day': '2026-12-14',
      'at': at('2026-12-14T08:00'),
      'startAt': at('2026-12-14T08:30'),
      'endAt': at('2026-12-14T09:30'),
      'tasks': [
        for (final t in defaultRoutines.commitments.single.tasks) t.toJson(),
      ],
      'style': 'alarm',
      'vibrate': true,
    });
    expect(list[1]['kind'], 'wake');
    expect(list[1]['day'], '2026-12-15');
    expect(
      [for (final a in list) '${a['day']} ${a['kind']}'],
      [
        '2026-12-14 commitment',
        '2026-12-15 wake',
        '2026-12-16 wake',
        '2026-12-16 commitment',
        '2026-12-17 wake',
        '2026-12-18 wake',
        '2026-12-18 commitment',
        '2026-12-19 wake',
        '2026-12-20 wake',
      ],
    );
  });

  test(
    'a commitment whose ring time has passed stays planned until it starts',
    () {
      // Monday 8:10: the gym alarm (8:00) is past but the gym (8:30) isn't, so the phone still gets
      // it and rings straight away. From 8:30 it is gone.
      final before = routinePlanFor(
        routines,
        zone: zone,
        now: at('2026-12-14T08:10'),
      );
      expect(alarms(before).first['day'], '2026-12-14');
      expect(alarms(before).first['kind'], 'commitment');
      expect(alarms(before).first['at'], at('2026-12-14T08:00'));
      final started = routinePlanFor(
        routines,
        zone: zone,
        now: at('2026-12-14T08:30'),
      );
      expect(alarms(started).first['day'], '2026-12-15');
    },
  );

  test(
    'a test alarm rings in 10 s, with the start its tasks and buffer after',
    () {
      final gym = routines.commitments.single;
      final now = at('2026-12-20T04:21');
      final alarm = testAlarmFor(gym, zone: zone, now: now);
      expect(alarm['day'], '2026-12-20');
      expect(alarm['at'], now + 10000);
      // Gym 8:30-9:30, rings 8:00: the start is 30 min after the ring, the end an hour later.
      expect(alarm['startAt'], now + 10000 + 30 * 60000);
      expect(alarm['endAt'], now + 10000 + 90 * 60000);
      expect(alarm['test'], true);
      expect((alarm['tasks']! as List).length, gym.tasks.length);
    },
  );

  test(
    'the wake alarm shows what is coming up that day and breakfast at 9:30',
    () {
      final plan = routinePlanFor(
        routines,
        zone: zone,
        now: at('2026-12-15T22:00'),
      );
      final wednesday = alarms(plan).first;
      expect(wednesday, {
        'kind': 'wake',
        'day': '2026-12-16',
        'at': at('2026-12-16T07:45'),
        'style': 'alarm',
        'vibrate': true,
        'coming': [
          {'name': 'Gym', 'at': at('2026-12-16T08:30')},
        ],
        'breakfastAt': at('2026-12-16T09:30'),
      });
    },
  );

  test('breakfast is 30 min after a late wake alarm (ADR 0053)', () {
    final plan = routinePlanFor(
      routines.copyWith(
        wake: routines.wake.copyWith(dayTimes: {'2026-12-16': 10 * 60}),
      ),
      zone: zone,
      now: at('2026-12-15T22:00'),
    );
    final wake = alarms(plan).firstWhere((a) => a['kind'] == 'wake');
    expect(wake['at'], at('2026-12-16T10:00'));
    expect(wake['breakfastAt'], at('2026-12-16T10:30'));
  });

  test('defaults ring nothing, and a commitment that is off never rings', () {
    expect(
      alarms(
        routinePlanFor(
          defaultRoutines,
          zone: zone,
          now: at('2026-12-14T00:00'),
        ),
      ),
      isEmpty,
    );
    final off = routines.copyWith(
      wake: routines.wake.copyWith(on: false),
      commitments: [routines.commitments.single.copyWith(on: false)],
    );
    expect(
      alarms(routinePlanFor(off, zone: zone, now: at('2026-12-14T00:00'))),
      isEmpty,
    );
  });

  test('a day with its own wake time rings then; the rest at the usual time (ADR 0032)', () {
    // Tuesday at 7:00, Saturday at 9:00.
    final varied = routines.copyWith(
      wake: routines.wake.copyWith(
        byDay: [null, 7 * 60, null, null, null, 9 * 60, null],
      ),
    );
    final wakes = {
      for (final a in alarms(
        routinePlanFor(varied, zone: zone, now: at('2026-12-14T00:00')),
      ))
        if (a['kind'] == 'wake') a['day']: a['at'],
    };
    expect(wakes['2026-12-14'], at('2026-12-14T07:45'));
    expect(wakes['2026-12-15'], at('2026-12-15T07:00'));
    expect(wakes['2026-12-19'], at('2026-12-19T09:00'));
  });

  test('each alarm carries its style; quiet stops and a pause ring nothing (ADR 0032)', () {
    final styled = routines.copyWith(
      wake: routines.wake.copyWith(
        style: AlertStyle.notification,
        vibrate: false,
      ),
      commitments: [
        routines.commitments.single.copyWith(style: AlertStyle.quiet),
      ],
    );
    final list = alarms(
      routinePlanFor(styled, zone: zone, now: at('2026-12-14T00:00')),
    );
    expect({for (final a in list) a['kind']}, {'wake'});
    expect(list.first['style'], 'notification');
    expect(list.first['vibrate'], false);
    expect(
      alarms(
        routinePlanFor(
          routines.copyWith(paused: true),
          zone: zone,
          now: at('2026-12-14T00:00'),
        ),
      ),
      isEmpty,
    );
  });

  group('at any time (ADR 0042)', () {
    List<Map<String, Object?>> monday(List<DayRun> runs, String now) => [
      for (final a in alarms(
        routinePlanFor(routines, zone: zone, now: mondayAt(now), runs: runs),
      ))
        if (a['day'] == '2026-12-14' && a['kind'] == 'commitment') a,
    ];

    test('a gym set for later rings today only, less what is done', () {
      final [a] = monday([
        usualGym(skipped: true, done: {'teeth': '08:04', 'clothes': '08:09'}),
        byHand(),
      ], '12:00');
      expect((a['runId'], a['at']), ('hand', mondayAt('17:08')));
      expect(a['startAt'], mondayAt('17:30'));
    });

    test('one that is over, started or taken off rings nothing', () {
      expect(monday([byHand(startedAt: '17:00')], '17:05'), isEmpty);
      expect(monday([byHand()], '18:31'), isEmpty);
      expect(monday([byHand(skipped: true)], '12:00'), isEmpty);
    });

    test('been already this morning: the usual alarm stays quiet today', () {
      final went = byHand(arrivedAt: '07:10', timed: false);
      expect(monday([went], '07:50'), isEmpty);
      expect(monday(const [], '07:50'), hasLength(1));
    });

    test('steps already done shorten nothing on the usual alarm', () {
      final [a] = monday([
        byHand(
          of: 'routine',
          commitmentId: 'ready',
          timed: false,
          startedAt: '07:00',
          arrivedAt: '07:05',
          done: {'teeth': '07:04'},
        ),
      ], '07:50');
      expect(a['at'], mondayAt('08:00'));
      expect(
        (a['tasks']! as List).cast<Map<String, Object?>>().first['doneAt'],
        mondayAt('07:04'),
      );
    });
  });

  group('just once (ADR 0043)', () {
    List<Map<String, Object?>> on(
      String day,
      Commitment once, {
      List<DayRun> runs = const [],
      Routines? usual,
      String now = '2026-12-14T07:00',
    }) {
      final r = usual ?? routines;
      return [
        for (final a in alarms(
          routinePlanFor(
            r.copyWith(commitments: [...r.commitments, once]),
            zone: zone,
            now: at(now),
            runs: runs,
          ),
        ))
          if (a['day'] == day) a,
      ];
    }

    test('rings on its day, the steps before leaving, and never again', () {
      final [wake, a] = on('2026-12-15', movie());
      expect(wake['kind'], 'wake');
      expect(a['at'], at('2026-12-15T14:12'));
      expect(a['leaveAt'], at('2026-12-15T14:25'));
      expect(a['startAt'], at('2026-12-15T15:00'));
      expect(a['oneTime'], isTrue);
      expect(
        on('2026-12-16', movie()).map((a) => a['id']),
        isNot(contains('movie')),
      );
    });

    test('a gym before it says when to be home by; one it skips is off', () {
      final both = on('2026-12-16', movie(date: '2026-12-16'));
      final gym = both.singleWhere((a) => a['id'] == 'gym');
      expect(gym['homeBy'], {'name': 'Movie', 'at': at('2026-12-16T14:12')});
      expect(gym.containsKey('leaveAt'), isFalse);
      final skipped = on(
        '2026-12-16',
        movie(date: '2026-12-16', skips: ['gym']),
      );
      expect(skipped.map((a) => a['id']), isNot(contains('gym')));
    });

    test(
      'the wake alarm rings earlier that day, even if it is usually off',
      () {
        final early = movie(wakeMinutes: 400);
        expect(on('2026-12-15', early).first['at'], at('2026-12-15T06:40'));
        final off = routines.copyWith(wake: routines.wake.copyWith(on: false));
        final day = on('2026-12-15', early, usual: off);
        expect(day.first['at'], at('2026-12-15T06:40'));
        expect(on('2026-12-16', early, usual: off).map((a) => a['kind']), [
          'commitment',
        ]);
      },
    );

    test('a skipped gym and wake alarm do not ring that day (ADR 0049)', () {
      final skipped = routines.copyWith(
        wake: routines.wake.copyWith(offDays: const ['2026-12-16']),
        commitments: [
          for (final c in routines.commitments)
            c.id == 'gym' ? c.copyWith(offDays: const ['2026-12-16']) : c,
        ],
      );
      List<Object?> ringing(Routines r, String now) => [
        for (final a in alarms(routinePlanFor(r, zone: zone, now: at(now))))
          if (a['day'] == '2026-12-16' || a['day'] == '2026-12-23')
            '${a['day']} ${a['id'] ?? a['kind']}',
      ];
      expect(
        ringing(routines, '2026-12-14T12:00'),
        containsAll(['2026-12-16 wake', '2026-12-16 gym']),
      );
      expect(ringing(skipped, '2026-12-14T12:00'), isEmpty);
      expect(
        ringing(skipped, '2026-12-20T12:00'),
        containsAll(['2026-12-23 wake', '2026-12-23 gym']),
        reason: 'back by itself the week after',
      );
    });

    test('a gym and wake alarm at another time ring then (ADR 0050)', () {
      final moved = routines.copyWith(
        wake: routines.wake.copyWith(dayTimes: const {'2026-12-16': 400}),
        commitments: [
          for (final c in routines.commitments)
            c.id == 'gym' ? c.copyWith(dayTimes: const {'2026-12-16': 600}) : c,
        ],
      );
      final on = {
        for (final a in alarms(
          routinePlanFor(moved, zone: zone, now: at('2026-12-14T12:00')),
        ))
          if (a['day'] == '2026-12-16') a['id'] ?? a['kind']: a,
      };
      expect(on['wake']!['at'], at('2026-12-16T06:40'));
      final gym = on['gym']!;
      expect(gym['startAt'], at('2026-12-16T10:00'));
      expect(gym['endAt'], at('2026-12-16T11:00'));
      expect(gym['at'], at('2026-12-16T09:30'));
    });

    test('steps done at the gym are done, and the alarm does not move', () {
      final a = on(
        '2026-12-14',
        movie(date: '2026-12-14'),
        now: '2026-12-14T12:00',
        runs: [
          usualGym(arrivedAt: '08:24', done: {'teeth': '08:04'}),
        ],
      ).singleWhere((a) => a['id'] == 'movie');
      expect(a['at'], at('2026-12-14T14:12'));
      final tasks = (a['tasks']! as List).cast<Map<String, Object?>>();
      expect(tasks.map((t) => t['doneAt']), [mondayAt('08:04'), null, null]);
    });
  });
}
