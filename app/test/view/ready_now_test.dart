// Seam: "Get ready now" (lib/view/ready_now.dart, ADR 0044), pure: how long there is and what is
// left out in, whether it fits and the list the phone starts out. Monday 2026-12-14, 2:00 pm.

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/view/any_time.dart';
import 'package:ankr/view/ready_now.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';
import '../support/meals.dart';

void main() {
  initTimeZones();
  const zone = 'America/Toronto';
  final now = mondayAt('14:00');

  const steps = [
    RoutineTask(id: 'face', name: 'Wash my face', minutes: 3),
    RoutineTask(id: 'dress', name: 'Get dressed', minutes: 7),
    RoutineTask(id: 'bag', name: 'Pack my bag', minutes: 5),
  ];
  final routine = AnyTimeThing.routine(
    const SharedRoutine(
      id: 'getting-ready',
      name: 'Getting ready',
      tasks: steps,
    ),
    prepMinutes: 5,
  );

  ReadyNow plan(int minutes, {Map<String, int> ticks = const {}}) => ReadyNow(
    routine: routine,
    minutes: minutes,
    ticks: ticks,
    meals: noMeals,
  );

  (String, String, bool) fit(ReadyNow p) {
    final f = p.fit(now, zone);
    return (f.title, f.line, f.fits);
  }

  test(
    'to be ready: what is to spare, or how much too long and when really',
    () {
      expect(fit(plan(30)), (
        'It fits, with 10 min to spare',
        '20 min of steps, ready by 2:30 at the latest',
        true,
      ));
      expect(fit(plan(20)).$1, 'It fits exactly');
      expect(fit(plan(10)), (
        '10 min too long',
        'Leave a step out, or be ready around 2:20.',
        false,
      ));
    },
  );

  test('to be there: the trip comes off the time first', () {
    final there = plan(35).to(ReadyAim.there);
    expect(fit(there), (
      'It fits exactly',
      '20 min of steps, then head out by 2:20',
      true,
    ));
    expect(fit(there.tripOf(20)), (
      '5 min too long',
      'Leave a step out, or be there around 2:40.',
      false,
    ));
    expect(there.leaveLine(now, zone), 'Head out by 2:20');
  });

  test('a trip longer than the time says so, with and without steps', () {
    final there = plan(10).to(ReadyAim.there);
    expect(fit(there), (
      'The trip alone takes 15 min',
      'With these steps, you’d be there around 2:35.',
      false,
    ));
    expect(there.leaveLine(now, zone), 'Head out right away');
    // Only "Mental preparation" is left, which every list has.
    final bare = steps.fold(there, (p, t) => p.toggled(t.id));
    expect(
      bare.fit(now, zone).line,
      'With these steps, you’d be there around 2:20.',
    );
  });

  test('a step left out gives its time back, and can be put back', () {
    final less = plan(15).toggled('dress');
    expect(less.fit(now, zone).title, 'It fits, with 2 min to spare');
    expect(less.toggled('dress').stepMinutes(now, zone), 20);
    expect(less.doing(routine).leftOut, isEmpty);
  });

  test('steps done earlier today don’t count, unless all of them were', () {
    final some = plan(30, ticks: {'face': mondayAt('08:04')});
    expect(some.stepMinutes(now, zone), 17);
    final all = plan(30, ticks: {for (final t in steps) t.id: now - 1});
    expect(all.stepMinutes(now, zone), 20);
  });

  test('the time and the trip stay within their ranges', () {
    expect(plan(5).inMinutes(0).minutes, 5);
    expect(plan(180).inMinutes(185).minutes, 180);
    expect(plan(30).tripOf(0).tripMinutes, 5);
  });

  test('the phone starts it with the time, the trip and what was left out', () {
    final alarm = plan(30, ticks: {'face': mondayAt('08:04')})
        .to(ReadyAim.there)
        .toggled('bag')
        .alarm(runId: 'r', day: '2026-12-14', now: now, zone: zone);
    expect(
      (alarm['at'], alarm['startAt'], alarm['leaveAt'], alarm['endAt']),
      (now, mondayAt('14:30'), mondayAt('14:15'), mondayAt('15:30')),
    );
    expect(alarm['once'], {
      'of': 'routine',
      'timed': true,
      'endAt': mondayAt('15:30'),
      'aim': 'there',
    });
    expect(
      [
        for (final t in (alarm['tasks']! as List).cast<Map<String, Object?>>())
          (t['id'], t['doneAt'], t['leftOut']),
      ],
      [
        ('prep', null, null),
        ('face', mondayAt('08:04'), null),
        ('dress', null, null),
        ('bag', null, true),
      ],
    );
    final ready = plan(30)
        .alarm(runId: 'r', day: '2026-12-14', now: now, zone: zone);
    expect(ready.containsKey('leaveAt'), isFalse);
  });
}
