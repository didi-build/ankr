// Unit seam: My rhythm's Wake up and Commitments edits and words (lib/view/routine_settings.dart).
// The limits themselves are lib/core/routines.dart's, checked against the TypeScript in
// test/core_cases_test.dart; this proves each tap makes the right change and never a bad one.

import 'package:ankr/core/routines.dart';
import 'package:ankr/view/routine_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart' show ownTasksOnly;

/// [r] with a second commitment, [id], that has no steps yet.
Routines withAnother(Routines r, String id) => r.copyWith(
  commitments: [
    ...r.commitments,
    Commitment(
      id: id,
      name: 'Swim',
      startMinutes: 18 * 60,
      endMinutes: 19 * 60,
      days: 0,
      bufferMinutes: 5,
      on: true,
      tasks: const [],
    ),
  ],
);

void main() {
  final r = ownTasksOnly;
  final gym = r.commitments.single;

  test('names days the short way', () {
    expect(daysLabel(everyDay), 'Every day');
    expect(daysLabel(weekdays), 'Weekdays');
    expect(daysLabel(weekend), 'Weekends');
    expect(daysLabel(0), 'No days');
    expect(daysLabel(0x15), 'Mon, Wed, Fri');
  });

  test(
    'shows the span and the ring time, worked out from the tasks and buffer',
    () {
      expect(spanLabel(gym), '8:30 to 9:30 am');
      expect(
        spanLabel(
          gym.copyWith(startMinutes: 11 * 60 + 30, endMinutes: 12 * 60 + 30),
        ),
        '11:30 am to 12:30 pm',
      );
      expect(ringLabel(gym), (
        at: '7:55 am',
        why: '30 min of tasks + 5 min buffer',
      ));
    },
  );

  test('day chips, the wake alarm and the buffer change one thing each', () {
    final monday = toggleDay(r, 'gym', 0)!;
    expect(monday.commitments.single.days, 1);
    expect(toggleDay(monday, 'gym', 0)!.commitments.single.days, 0);
    expect(setWakeOn(r, true)!.wake.on, isTrue);
    expect(setWakeTime(r, 7 * 60)!.wake.minutes, 420);
    expect(toggleWakeDay(r, 6)!.wake.days, 0x3f);
    expect(stepBuffer(r, 'gym', 1)!.commitments.single.bufferMinutes, 6);
  });

  test('a task moves to a new place; a bad place changes nothing', () {
    List<String> ids(Routines? x) => [
      for (final t in x!.commitments.single.tasks) t.id,
    ];
    expect(ids(moveTask(r, gym.id, 4, 2)), [
      'prep',
      'teeth',
      'bag',
      'clothes',
      'water',
      'out',
    ]);
    expect(ids(moveTask(r, gym.id, 1, 5)), [
      'prep',
      'clothes',
      'water',
      'bag',
      'out',
      'teeth',
    ]);
    expect(ids(moveTask(r, gym.id, 9, 0)), ids(r));
    // "Mental preparation" stays first (ADR 0054), even with a task dropped above it.
    expect(ids(moveTask(r, gym.id, 0, 3)), ids(r));
    expect(ids(moveTask(r, gym.id, 1, 0)), ids(r));
  });

  test('a tap past a limit changes nothing', () {
    final noBuffer = stepBuffer(
      r.copyWith(commitments: [gym.copyWith(bufferMinutes: 0)]),
      'gym',
      -1,
    );
    expect(noBuffer, isNull);
    final oneMinute = r.copyWith(
      commitments: [
        gym.copyWith(
          tasks: [const RoutineTask(id: 't', name: 'T', minutes: 1)],
        ),
      ],
    );
    expect(stepTask(oneMinute, 'gym', 't', -1), isNull);
    // A 0:30 start with 25 min of tasks and 5 of buffer would ring before midnight.
    expect(setStart(r, 'gym', 20), isNull);
  });

  test('moving the start keeps the length; the end moves alone', () {
    final later = setStart(r, 'gym', 10 * 60)!.commitments.single;
    expect((later.startMinutes, later.endMinutes), (600, 660));
    expect(setEnd(r, 'gym', 9 * 60), isNotNull);
    expect(setEnd(r, 'gym', 8 * 60), isNull, reason: 'end before start');
  });

  test(
    'a removed task leaves the others in order; a wrong id changes nothing',
    () {
      final done = removeTask(r, 'gym', 'water')!;
      expect(done.commitments.single.tasks.map((t) => t.id), [
        'prep',
        'teeth',
        'clothes',
        'bag',
        'out',
      ]);
      expect(removeTask(r, 'gym', 'nope'), isNull);
    },
  );

  test('a task gets small items: added, renamed, taken off, at most 8', () {
    final one = addTaskItem(r, 'gym', 'out', '  Grab a protein bar ')!;
    expect(one.commitments.single.tasks.last.items, ['Grab a protein bar']);
    final two = addTaskItem(one, 'gym', 'out', 'Keys')!;
    expect(
      renameTaskItem(
        two,
        'gym',
        'out',
        1,
        'House keys',
      )!.commitments.single.tasks.last.items,
      ['Grab a protein bar', 'House keys'],
    );
    expect(
      removeTaskItem(two, 'gym', 'out', 0)!.commitments.single.tasks.last.items,
      ['Keys'],
    );
    expect(
      moveTaskItem(
        two,
        'gym',
        'out',
        0,
        1,
      )!.commitments.single.tasks.last.items,
      ['Keys', 'Grab a protein bar'],
    );
    expect(addTaskItem(r, 'gym', 'out', '   '), isNull);
    var full = r;
    for (var i = 0; i < 8; i++) {
      full = addTaskItem(full, 'gym', 'out', 'Item $i')!;
    }
    expect(addTaskItem(full, 'gym', 'out', 'One more'), isNull);
    expect(two.commitments.single.tasks.last.toJson()['items'], [
      'Grab a protein bar',
      'Keys',
    ]);
  });

  test('adds and renames tasks and commitments; an empty name is refused', () {
    final added = addTask(r, 'gym', 'new-1')!.commitments.single.tasks.last;
    expect((added.name, added.minutes), ('New task', 5));
    expect(
      renameTask(
        r,
        'gym',
        'teeth',
        '  Floss  ',
      )!.commitments.single.tasks[1].name,
      'Floss',
    );
    expect(renameTask(r, 'gym', 'teeth', '   '), isNull);
    final two = withAnother(r, 'c-2');
    expect(renameCommitment(two, 'c-2', 'Swim')!.commitments.last.name, 'Swim');
    expect(removeCommitment(two, 'c-2').commitments, hasLength(1));
  });

  group('shared routines (ADR 0033)', () {
    // The gym's teeth and clothes made into a routine, then used by meeting friends too.
    final made = makeRoutine(
      r,
      'gym',
      {'teeth', 'clothes'},
      ' Getting ready ',
      'ready',
    )!;
    final both = useRoutine(
      addTask(withAnother(made, 'friends'), 'friends', 'gift')!,
      'friends',
      'ready',
    )!;
    Commitment plan(Routines x, String id) =>
        x.commitments.firstWhere((c) => c.id == id);
    List<String> names(Routines x, String owner) => [
      for (final t in tasksOf(x, owner)!) t.name,
    ];

    test('are made from a plan\'s own tasks, which stay where they are', () {
      expect(made.shared.single.name, 'Getting ready');
      expect(names(made, 'ready'), ['Brush my teeth', 'Put on gym clothes']);
      expect(names(made, 'gym'), names(r, 'gym'));
      expect(ringMinutes(plan(made, 'gym')), ringMinutes(gym));
      expect(makeRoutine(r, 'gym', {}, 'X', 'x'), isNull);
      expect(
        makeRoutine(made, 'gym', {'teeth'}, 'X', 'x'),
        isNull,
        reason: 'already shared',
      );
    });

    test('go to the top of a plan that adds them', () {
      expect(names(both, 'friends'), [
        'Mental preparation',
        'Brush my teeth',
        'Put on gym clothes',
        'New task',
      ]);
      expect(usedByLabel(both, 'ready'), 'Used by Gym and Swim');
      expect(stepsLabel(both.shared.single), '2 steps · 8 min');
    });

    test('a step changed in the routine changes every plan', () {
      final longer = stepTask(both, 'ready', 'teeth', 2)!;
      expect(ringMinutes(plan(longer, 'gym')), ringMinutes(gym) - 2);
      expect(plan(longer, 'friends').tasks[1].minutes, 5);
    });

    test('a step changed in one plan stays just there, until it\'s usual', () {
      final here = renameTask(both, 'friends', 'clothes', 'Put on a shirt')!;
      expect(names(here, 'gym')[2], 'Put on gym clothes');
      final t = plan(here, 'friends').tasks[2];
      expect(usualName(here, t), 'Usually: Put on gym clothes');
      // The routine's new name reaches the gym only; its minutes reach both.
      final after = stepTask(
        renameTask(here, 'ready', 'clothes', 'Get dressed')!,
        'ready',
        'clothes',
        1,
      )!;
      expect(names(after, 'gym')[2], 'Get dressed');
      expect(names(after, 'friends')[2], 'Put on a shirt');
      expect(plan(after, 'friends').tasks[2].minutes, 6);
      final usual = useUsual(after, 'friends', 'clothes')!;
      expect(names(usual, 'friends')[2], 'Get dressed');
      expect(plan(usual, 'friends').tasks[2].link!.changed, isEmpty);
      // Typing the usual name again does the same.
      expect(
        plan(
          renameTask(here, 'friends', 'clothes', 'Put on gym clothes')!,
          'friends',
        ).tasks[2].link!.changed,
        isEmpty,
      );
    });

    test('a step left out of one plan stays out, and in the others', () {
      final out = removeTask(both, 'gym', 'teeth')!;
      expect(plan(out, 'gym').uses.single.leftOut, ['teeth']);
      final later = stepTask(out, 'ready', 'teeth', 1)!;
      expect(names(later, 'gym'), isNot(contains('Brush my teeth')));
      expect(names(later, 'friends'), contains('Brush my teeth'));
      // The last one gone, the plan no longer uses the routine.
      final none = removeTask(out, 'gym', 'clothes')!;
      expect(plan(none, 'gym').uses, isEmpty);
      expect(validRoutines(none), isTrue);
    });

    test('a step removed from the routine leaves every plan', () {
      final gone = removeTask(both, 'ready', 'teeth')!;
      expect(names(gone, 'gym'), isNot(contains('Brush my teeth')));
      expect(names(gone, 'friends'), isNot(contains('Brush my teeth')));
    });

    test('a plan stops using one; deleting it leaves the steps', () {
      final stopped = stopUsingRoutine(both, 'friends', 'ready')!;
      expect(names(stopped, 'friends'), ['Mental preparation', 'New task']);
      final deleted = removeRoutine(both, 'ready');
      expect(names(deleted, 'friends'), names(both, 'friends'));
      expect(plan(deleted, 'friends').tasks.every((t) => t.link == null), true);
      expect(validRoutines(deleted), isTrue);
      // Made again from the gym, it takes over the copies friends kept.
      final again = useRoutine(
        makeRoutine(deleted, 'gym', {'teeth', 'clothes'}, 'Ready', 'r2')!,
        'friends',
        'r2',
      )!;
      expect(names(again, 'friends'), names(both, 'friends'));
      expect(plan(again, 'friends').tasks[1].link?.routineId, 'r2');
    });

    test('a new one starts empty, and is named', () {
      final one = addRoutine(r, 'x')!;
      expect(stepsLabel(one.shared.single), 'No steps yet');
      expect(usedByLabel(one, 'x'), 'Not used yet');
      expect(renameRoutine(one, 'x', 'Night')!.shared.single.name, 'Night');
      expect(renameRoutine(one, 'x', ' '), isNull);
    });
  });

  group('the day timeline (ADR 0032)', () {
    final on = r.copyWith(wake: r.wake.copyWith(on: true, days: everyDay));

    test('a day\'s own wake time, and the usual time clears it', () {
      final tuesday = setWakeTimeOn(on, 2, 420)!;
      expect(wakeMinutesOn(tuesday.wake, 2), 420);
      expect(wakeMinutesOn(tuesday.wake, 1), on.wake.minutes);
      expect(wakeDiffersOn(tuesday, 2), isTrue);
      expect(wakeDiffersOn(on, 2), isFalse);
      final back = setWakeTimeOn(tuesday, 2, on.wake.minutes)!;
      expect(back.wake.byDay, usualEveryDay);
    });

    test('a new usual time keeps the days with their own time', () {
      final tuesday = setWakeTimeOn(on, 2, 420)!;
      final moved = setUsualWakeTime(tuesday, 480)!;
      expect(wakeMinutesOn(moved.wake, 1), 480);
      expect(wakeMinutesOn(moved.wake, 2), 420);
      // A day that now matches the usual time follows it again.
      expect(setUsualWakeTime(tuesday, 420)!.wake.byDay, usualEveryDay);
    });

    test('Copy to other days makes one day\'s time every day\'s', () {
      final copied = copyWakeToAll(setWakeTimeOn(on, 2, 420)!, 2)!;
      expect(copied.wake.minutes, 420);
      expect(copied.wake.byDay, usualEveryDay);
    });

    test('style, vibrate and pause', () {
      expect(setWakeStyle(r, AlertStyle.quiet)!.wake.style, AlertStyle.quiet);
      expect(setWakeVibrate(r, false)!.wake.vibrate, isFalse);
      expect(
        setCommitmentStyle(
          r,
          gym.id,
          AlertStyle.notification,
        )!.commitments.single.style,
        AlertStyle.notification,
      );
      expect(
        setCommitmentVibrate(r, gym.id, false)!.commitments.single.vibrate,
        isFalse,
      );
      expect(setPaused(r, true).paused, isTrue);
    });
  });
}
