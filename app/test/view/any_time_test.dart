// Seam: lib/view/any_time.dart, pure: the day's runs in, what a list started by hand begins with,
// its run and its alarm out (ADR 0042).

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/view/any_time.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';

const _zone = 'America/Toronto';

final _gym = bareRoutines.commitments.single;
final _ready = bareRoutines.shared.single;

void main() {
  initTimeZones();

  final gym = AnyTimeThing.commitment(_gym);
  final ready = AnyTimeThing.routine(_ready, prepMinutes: 5);
  final morning = usualGym(done: {'teeth': '08:04', 'clothes': '08:09'});

  test('every list has a Mental preparation of its own (ADR 0054)', () {
    final done = {prepId: 1, 'teeth': 2, 'clothes': 3};
    expect(ready.tasks.first.id, prepId);
    expect(ready.startingWith({prepId: 1, 'teeth': 2}), {'teeth': 2});
    // Done in full without counting it, so the routine starts afresh.
    expect(ready.startingWith(done), isEmpty);
    final listed = {'prep': '08:01', 'teeth': '08:04'};
    expect(carriedTicks([usualGym(done: listed)], before: mondayAt('17:00')), {
      'teeth': mondayAt('08:04'),
    });
    // Logged afterwards, nobody knows about it.
    final events =
        ready.wentBody(mondayAt('10:00'), const {})['tasks']! as List;
    expect(
      [for (final e in events) (e as Map)['taskId']],
      ['teeth', 'clothes'],
    );
  });

  group('steps ticked earlier that day', () {
    Set<String> carried(List<DayRun> runs, {String before = '17:00'}) =>
        carriedTicks(runs, before: mondayAt(before)).keys.toSet();

    test('go into the next list, each with when it was done', () {
      expect(carriedTicks([morning], before: mondayAt('17:00')), {
        'teeth': mondayAt('08:04'),
        'clothes': mondayAt('08:09'),
      });
      expect(carried([morning], before: '08:05'), {'teeth'});
      expect(
        carriedTicks([morning], except: 'usual', before: mondayAt('17:00')),
        isEmpty,
      );
    });

    test('are used up by arriving somewhere, not by getting ready alone', () {
      expect(
        carried([
          usualGym(done: {'teeth': '08:04'}, arrivedAt: '08:28'),
        ]),
        isEmpty,
      );
      expect(
        carried([
          byHand(
            of: 'routine',
            commitmentId: _ready.id,
            startedAt: '10:00',
            arrivedAt: '10:10',
            done: {'teeth': '10:05'},
          ),
        ]),
        {'teeth'},
      );
    });

    test('a routine done in full starts afresh, a gym never does', () {
      final all = {for (final t in _gym.tasks) t.id: 1};
      expect(ready.startingWith(all), isEmpty);
      expect(ready.startingWith({'teeth': 1}), {'teeth': 1});
      expect(gym.startingWith(all), all);
    });
  });

  group('the alarm for later today', () {
    Map<String, Object?> alarm(AnyTimeThing thing, Map<String, int> ticks) =>
        thing.alarm(
          runId: 'r2',
          day: '2026-12-14',
          startAt: mondayAt('17:30'),
          timed: true,
          ticks: ticks,
        );

    test('rings the steps left and the buffer before the start', () {
      // 25 min of steps and 5 to spare; 17 with teeth and clothes done.
      expect(alarm(gym, const {})['at'], mondayAt('17:00'));
      final left = alarm(gym, {'teeth': 1, 'clothes': 2});
      expect(left['at'], mondayAt('17:08'));
      expect(
        [for (final t in left['tasks']! as List) (t as Map)['doneAt']],
        [1, 2, null, null, null],
      );
      expect(left['runId'], 'r2');
      expect(left['endAt'], mondayAt('18:30'));
    });

    test('getting ready alone rings at its own time', () {
      expect(alarm(ready, const {})['at'], mondayAt('17:30'));
    });

    test('rings even for a gym that is usually quiet', () {
      final quiet = AnyTimeThing.commitment(
        _gym.copyWith(style: AlertStyle.quiet),
      );
      expect(quiet.style, AlertStyle.alarm);
    });
  });

  test('already went: a gym keeps only the time', () {
    final body = gym.wentBody(mondayAt('17:24'), const {'teeth': 1});
    expect(body['arrivedAt'], mondayAt('17:24'));
    expect(body['tasks'], isEmpty);
    expect((body['plan']! as Map)['tasks'], isEmpty);
  });

  test('already got ready: only the steps not ticked go in at that time', () {
    List<(Object?, Object?)> steps(Map<String, int> ticks) => [
      for (final e in ready.wentBody(500, ticks)['tasks']! as List)
        ((e as Map)['taskId'], e['at']),
    ];
    expect(steps({'teeth': 100}), [('clothes', 500)]);
    expect(steps({'teeth': 100, 'clothes': 200}), [
      ('teeth', 500),
      ('clothes', 500),
    ]);
  });

  group('where it stands, for the + button', () {
    ThingToday today(AnyTimeThing thing, List<DayRun> runs, String now) =>
        thingToday(
          thing,
          commitment: thing.of == OnceOf.commitment
              ? _gym.copyWith(days: 0x9)
              : null,
          runs: runs,
          day: '2026-12-14',
          zone: _zone,
          now: mondayAt(now),
        );

    test('its usual time, then set, on the way, and done', () {
      expect(today(gym, const [], '12:00').line, 'Usually Mon, Thu at 8:30');
      final set = today(gym, [byHand()], '12:00');
      expect((set.line, set.planned?.id), ('Today at 5:30', 'hand'));
      final going = today(gym, [byHand(startedAt: '17:00')], '17:05');
      expect((going.line, going.runningId), ('On your way', 'hand'));
      expect(
        today(gym, [
          byHand(startedAt: '17:00', arrivedAt: '17:24'),
        ], '17:40').line,
        'Done today at 5:24',
      );
    });

    test('the usual list, open or left behind', () {
      expect(today(gym, [morning], '08:10').runningId, 'usual');
      expect(today(gym, [morning], '12:00').runningId, isNull);
    });

    test('getting ready counts its steps wherever they were ticked', () {
      expect(today(ready, [morning], '12:00').line, '2 of 2 done today');
      expect(
        today(ready, const [], '12:00').line,
        'Brush my teeth, Put on clothes',
      );
    });
  });

  test('a list closes by itself, or on "Not today"', () {
    OnceState state(DayRun run, String now) =>
        onceState(run, OnceRun.read(run)!, mondayAt(now));
    expect(state(byHand(), '18:00'), OnceState.planned);
    expect(state(byHand(), '18:30'), OnceState.gone);
    expect(state(byHand(startedAt: '17:00'), '18:30'), OnceState.gone);
    expect(state(byHand(skipped: true), '17:00'), OnceState.gone);
    expect(state(byHand(arrivedAt: '17:24'), '20:00'), OnceState.there);
  });

  test('a run whose routine is gone keeps its own name and steps', () {
    final run = byHand(commitmentId: 'gone', name: 'Pool');
    final thing = thingOf(run, OnceRun.read(run)!, bareRoutines);
    expect((thing.name, thing.tasks.length), ('Pool', 5));
  });

  test('a run without `once` is the week’s own', () {
    expect(OnceRun.read(morning), isNull);
  });

  test('just once keeps only the very same steps, even after the gym', () {
    final went = usualGym(
      arrivedAt: '08:24',
      done: {'teeth': '08:04', 'dress': '08:09'},
    );
    expect(sameSteps(movie().tasks, [went], before: mondayAt('14:12')), {
      'teeth': mondayAt('08:04'),
    }, reason: 'dressed for the gym, by other words, is not dressed');
    expect(sameSteps(movie().tasks, [went], before: mondayAt('08:00')), {});
  });
}
