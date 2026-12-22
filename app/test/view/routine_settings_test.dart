// Unit seam: My rhythm's Wake up and Commitments edits and words (lib/view/routine_settings.dart).
// The limits themselves are lib/core/routines.dart's, checked against the TypeScript in
// test/core_cases_test.dart; this proves each tap makes the right change and never a bad one.

import 'package:ankr/core/routines.dart';
import 'package:ankr/view/routine_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final gym = defaultRoutines.commitments.single;
  final r = defaultRoutines;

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
        at: '8:00 am',
        why: '25 min of tasks + 5 min buffer',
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
    expect(ids(moveTask(r, gym.id, 3, 1)), [
      'teeth',
      'bag',
      'clothes',
      'water',
      'out',
    ]);
    expect(ids(moveTask(r, gym.id, 0, 4)), [
      'clothes',
      'water',
      'bag',
      'out',
      'teeth',
    ]);
    expect(ids(moveTask(r, gym.id, 9, 0)), ids(r));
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

  test('a removed task comes back where it was with Undo', () {
    final done = removeTask(r, 'gym', 'water')!;
    expect(done.routines.commitments.single.tasks.map((t) => t.id), [
      'teeth',
      'clothes',
      'bag',
      'out',
    ]);
    expect(done.removed.index, 2);
    final back = restoreTask(done.routines, done.removed)!;
    expect(back.commitments.single.tasks.map((t) => t.id), [
      'teeth',
      'clothes',
      'water',
      'bag',
      'out',
    ]);
    expect(removeTask(r, 'gym', 'nope'), isNull);
  });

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
      )!.commitments.single.tasks.first.name,
      'Floss',
    );
    expect(renameTask(r, 'gym', 'teeth', '   '), isNull);
    final two = addCommitment(r, 'c-2')!;
    expect(two.commitments.last.name, 'New commitment');
    expect(
      two.commitments.last.days,
      0,
      reason: 'rings on no day until picked',
    );
    expect(renameCommitment(two, 'c-2', 'Swim')!.commitments.last.name, 'Swim');
    expect(removeCommitment(two, 'c-2').commitments, hasLength(1));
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

    test('+ Add to this day puts a new commitment on that day only', () {
      final added = addCommitmentOn(r, 'new', 3)!;
      expect(added.commitments.last.id, 'new');
      expect(added.commitments.last.days, 1 << 2);
    });
  });
}
