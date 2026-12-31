// Unit seam: when to eat around a plan (ADR 0047), pure: which meal lands on it, what each answer
// makes of "Be somewhere on time" and "Get ready now", when the live list asks, and the eating step
// that comes in ticked. The pages are tested in test/screens/eating_test.dart.

import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/alarms/routine_plan.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/view/any_time.dart';
import 'package:ankr/view/commitment_setup.dart';
import 'package:ankr/view/eating.dart';
import 'package:ankr/view/ready_now.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';
import '../support/meals.dart';

void main() {
  initTimeZones();
  const today = '2026-12-14';
  const tomorrow = '2026-12-15';
  const zone = 'America/Toronto';

  (String, int)? due(DayMeals m, int from, int to) =>
      switch (m.due(from: from, to: to)) {
        final meal? => (meal.title, meal.minutes),
        null => null,
      };

  group('the meal that lands on it', () {
    test('with nothing logged: from 9:30, a gap apart, until 9 pm', () {
      const m = DayMeals(day: tomorrow);
      expect(due(m, 9 * 60, 11 * 60), ('Breakfast', 9 * 60 + 30));
      expect(due(m, 10 * 60, 12 * 60), isNull);
      expect(due(m, 12 * 60, 14 * 60), ('Lunch', 12 * 60 + 30));
      // A snack can wait.
      expect(due(m, 15 * 60, 16 * 60), isNull);
      expect(due(m, 18 * 60, 20 * 60), ('Dinner', 18 * 60 + 30));
      expect(due(m, 21 * 60, 23 * 60), isNull);
      // Up to the end, not at it.
      expect(due(m, 8 * 60, 9 * 60 + 30), isNull);
    });

    test('today: a gap after the last log, and an overdue one is due now', () {
      const ate = DayMeals(day: today, logged: [8 * 60]);
      expect(due(ate, 9 * 60, 14 * 60), isNull);
      expect(due(ate, 9 * 60, 15 * 60), ('Lunch', 14 * 60));
      const late = DayMeals(day: today, now: 13 * 60);
      expect(due(late, 13 * 60, 14 * 60), ('Lunch', 13 * 60));
      expect(due(ate.on(tomorrow), 9 * 60, 11 * 60), (
        'Breakfast',
        9 * 60 + 30,
      ));
      expect(due(noMeals, 0, 24 * 60), isNull);
    });
  });

  test('a day that starts late: its first meal is 30 min after waking up', () {
    final m = DayMeals(
      day: tomorrow,
      routines: defaultRoutines.copyWith(
        wake: defaultRoutines.wake.copyWith(on: true, minutes: 10 * 60),
      ),
    );
    expect(due(m, 10 * 60, 12 * 60), ('Breakfast', 10 * 60 + 30));
    // Up earlier than usual to get ready: from 9:30 again.
    expect(due(m, 8 * 60, 10 * 60), ('Breakfast', 9 * 60 + 30));
  });

  group('the night before', () {
    const now = (day: today, minutes: 21 * 60);
    const ready = SharedRoutine(
      id: starterId,
      name: 'Getting ready',
      tasks: [RoutineTask(id: 'teeth', name: 'Brush my teeth', minutes: 10)],
    );
    final r = defaultRoutines.copyWith(commitments: [], shared: [ready]);
    SetupDraft at(int start) => SetupDraft.fresh(
      r,
      id: 'new',
      day: tomorrow,
      now: now,
      meals: const DayMeals(day: today, now: 21 * 60),
    ).at(start, now);
    List<String> steps(SetupDraft d) => [for (final t in d.tasks) t.id];

    test('eating first comes with it, and the alarm rings that much earlier', () {
      // 10:00, 30 min trip, 5 early, 15 min of steps with "Mental preparation".
      final d = at(10 * 60);
      expect(d.wayFor(d.meal!), EatWay.before);
      expect(steps(d), ['prep', 'eat', 'teeth']);
      expect((d.readyAt, d.ringAt), (9 * 60 + 10, 8 * 60 + 50));
      expect(d.eatClock(now), '8:55');
      expect(d.mealLine(d.meal!), 'Around 9:30, when you’d be on your way.');
      expect(d.foodBy(EatWay.before, -5).ringAt, 8 * 60 + 55);
      final longPrep = d.prepBy(5, now)!;
      expect((longPrep.ringAt, longPrep.stepsAt), (8 * 60 + 45, d.stepsAt));
      final bring = d.eating(EatWay.bring);
      expect(steps(bring), ['prep', 'teeth', 'pack']);
      expect((bring.stepsAt, bring.ringAt), (9 * 60 + 10, 9 * 60 + 5));
      // Longer to pack: all of it starts earlier. The time to eat stays.
      final longer = bring.foodBy(EatWay.bring, 10);
      expect((longer.stepsAt, longer.ringAt), (9 * 60, 8 * 60 + 55));
      expect(longer.eating(EatWay.before).ringAt, d.ringAt);
      expect(d.stepsAt, 9 * 60 + 15);
      final later = d.eating(EatWay.later);
      expect(steps(later), ['prep', 'teeth']);
      expect(later.ringAt, 9 * 60 + 10);
    });

    test('a meal while you are there is asked about, with nothing chosen', () {
      final d = at(12 * 60 + 30);
      expect(d.meal!.title, 'Lunch');
      expect(d.wayFor(d.meal!), EatWay.later);
      expect(steps(d), ['prep', 'teeth']);
    });

    test('nothing to ask without a meal on it, or every week', () {
      expect(at(8 * 60).meal, isNull);
      final weekly = at(10 * 60).every(week: true, now: now)!;
      expect(weekly.meal, isNull);
      expect(steps(weekly), ['prep', 'teeth']);
    });

    test('saved as steps, and read back as the same answer', () {
      final d = at(10 * 60).foodBy(EatWay.before, 10);
      final saved = d.saveIn(r, now)!.commitments.single;
      expect(
        [for (final t in saved.tasks) (t.id, t.name, t.minutes)],
        [
          ('prep', 'Mental preparation', 5),
          ('eat', 'Eat breakfast', 30),
          ('teeth', 'Brush my teeth', 10),
        ],
      );
      final back = SetupDraft.of(saved, meals: const DayMeals(day: today));
      expect(back.wayFor(back.meal!), EatWay.before);
      expect(back.ringAt, d.ringAt);
      expect(steps(back), steps(d));
      // Moved to where no meal lands, the eating step goes.
      expect(steps(back.at(8 * 60, now)), ['prep', 'teeth']);
      final packed = d
          .eating(EatWay.bring)
          .foodBy(EatWay.bring, 10)
          .saveIn(r, now)!
          .commitments
          .single;
      expect((packed.tasks.last.id, packed.tasks.last.minutes), ('pack', 15));
      final bring = SetupDraft.of(packed, meals: const DayMeals(day: today));
      expect(bring.wayFor(bring.meal!), EatWay.bring);
      expect(bring.times.pack, 15);
      final none = d.eating(EatWay.later).saveIn(r, now)!.commitments.single;
      final again = SetupDraft.of(none, meals: const DayMeals(day: today));
      expect(again.wayFor(again.meal!), EatWay.later);
    });
  });

  group('get ready now', () {
    final now = mondayAt('09:00');
    final routine = AnyTimeThing.routine(
      const SharedRoutine(
        id: 'getting-ready',
        name: 'Getting ready',
        tasks: [RoutineTask(id: 'dress', name: 'Get dressed', minutes: 10)],
      ),
      prepMinutes: 5,
    );
    ReadyNow plan(int minutes, {DayMeals meals = const DayMeals(day: today)}) =>
        ReadyNow(
          routine: routine,
          minutes: minutes,
          ticks: const {},
          meals: meals,
        );

    test(
      'asks when a meal is coming up, and eating first is chosen if it fits',
      () {
        final p = plan(45);
        final meal = p.meal(now, zone)!;
        expect(meal.title, 'Breakfast');
        expect(p.wayFor(meal, now, zone), EatWay.before);
        expect(p.fit(now, zone).title, 'It fits, with 10 min to spare');
        final short = plan(20);
        expect(short.wayFor(meal, now, zone), EatWay.later);
        expect(short.spareWith(EatWay.before), -15);
        expect(
          short.eating(EatWay.before).fit(now, zone).title,
          '15 min too long',
        );
        expect(
          plan(
            20,
            meals: const DayMeals(day: today, logged: [8 * 60]),
          ).meal(now, zone),
          isNull,
        );
      },
    );

    test('the time to pack counts, from 5 minutes to an hour', () {
      final p = plan(45).eating(EatWay.bring);
      expect(p.stepMinutes(now, zone), 20);
      expect(p.foodBy(EatWay.bring, 10).stepMinutes(now, zone), 30);
      expect(p.foodBy(EatWay.bring, -5).times.pack, 5);
      expect(p.foodBy(EatWay.bring, 90).times.pack, 60);
    });

    test('an overdue meal stays due as the minutes pass on the page', () {
      final p = plan(
        30,
        meals: const DayMeals(day: today, now: 10 * 60),
      );
      expect(p.meal(mondayAt('10:07'), zone)!.title, 'Breakfast');
    });

    test('the phone gets it as a step', () {
      List<Object?> ids(ReadyNow p) => [
        for (final t
            in (p.alarm(runId: 'r', day: today, now: now, zone: zone)['tasks']!
                    as List)
                .cast<Map<String, Object?>>())
          t['id'],
      ];
      expect(ids(plan(45)), ['prep', 'eat', 'dress']);
      expect(ids(plan(45).eating(EatWay.bring)), ['prep', 'dress', 'pack']);
      expect(ids(plan(45).eating(EatWay.later)), ['prep', 'dress']);
    });
  });

  group('the live list', () {
    ReadyRun run({
      List<ReadyTask> tasks = const [],
      bool oneTime = true,
      bool done = false,
    }) => ReadyRun(
      id: 'r',
      name: 'Appointment',
      startAt: mondayAt('10:00'),
      startedAt: mondayAt('08:55'),
      endAt: mondayAt('11:00'),
      leaveAt: mondayAt('09:25'),
      tasks: tasks,
      current: tasks.firstOrNull?.id ?? leave,
      done: done,
      oneTime: oneTime,
    );
    ReadyTask step(
      String id, {
      ReadyStatus status = ReadyStatus.open,
      int? loggedAt,
    }) => ReadyTask(
      id: id,
      name: id == eatStepId ? 'Eat breakfast' : id,
      minutes: 20,
      status: status,
      loggedAt: loggedAt,
    );
    const none = DayMeals(day: today);
    String? asks(ReadyRun r, [DayMeals m = none, String at = '09:00']) =>
        mealOn(r, m, mondayAt(at), zone)?.title;

    test('asks on a plan for one day, and says how it stands', () {
      expect(asks(run()), 'Breakfast');
      expect(wayLine(run()), 'Not decided yet');
      expect(wayLine(run(tasks: [step('eat')])), 'Before I go, ~20 min');
      expect(
        wayLine(run(tasks: [step('pack')])),
        'Bringing it with me, ~20 min',
      );
      expect(asks(run(oneTime: false)), isNull);
    });

    test('goes once eaten, packed, logged or over', () {
      expect(asks(run(tasks: [step('eat', status: ReadyStatus.done)])), isNull);
      expect(asks(run(tasks: [step('eat', loggedAt: 1)])), isNull);
      expect(
        asks(run(tasks: [step('pack', status: ReadyStatus.done)])),
        isNull,
      );
      expect(
        asks(run(), const DayMeals(day: today, logged: [8 * 60 + 58])),
        isNull,
      );
      expect(asks(run(done: true)), isNull);
      // No meal due before the end, but one was planned: still changeable.
      const early = DayMeals(day: today, logged: [8 * 60 + 30]);
      expect(asks(run(), early), isNull);
      expect(asks(run(tasks: [step('eat')]), early), 'Breakfast');
      expect(asks(run(tasks: [step('pack')]), early), 'Food');
    });

    test('eating reads as eating once logged', () {
      expect(step('eat').toLog, isTrue);
      final eating = step('eat', loggedAt: 1);
      expect((eating.toLog, eating.title), (false, 'Eating breakfast'));
    });
  });

  test('food logged before the alarm comes in ticked; the alarm stays', () {
    final c = movie(date: today).copyWith(
      startMinutes: 10 * 60,
      tasks: const [
        RoutineTask(id: 'eat', name: 'Eat breakfast', minutes: 20),
        RoutineTask(id: 'teeth', name: 'Brush my teeth', minutes: 10),
      ],
    );
    final r = defaultRoutines.copyWith(commitments: [c]);
    Map<String, Object?> alarm(List<int> logs) =>
        (routinePlanFor(
                  r,
                  zone: zone,
                  now: mondayAt('08:40'),
                  logs: logs,
                )['alarms']!
                as List)
            .cast<Map<String, Object?>>()
            .firstWhere((a) => a['kind'] == 'commitment');
    Object? eatenAt(Map<String, Object?> a) =>
        ((a['tasks']! as List).first as Map)['doneAt'];
    final log = mondayAt('08:35');
    expect(eatenAt(alarm([log])), log);
    expect(alarm([log])['at'], alarm(const [])['at']);
    expect(eatenAt(alarm(const [])), isNull);
    // Longer ago than the gap between meals, it was another meal.
    expect(eatenAt(alarm([mondayAt('01:00')])), isNull);
  });
}
