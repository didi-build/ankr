// Unit seam: My rhythm as a day (lib/view/rhythm_day.dart, ADR 0032): the day strip, one day's
// stops in time order with what each opens, the "Not on <day>s" list, and how Food nudges'
// Alarm / Notification / Quiet maps onto the nudge channels. Widgets are tested in
// test/screens/settings_page_test.dart; this proves the rules without them.

import 'package:ankr/alarms/phone_alarms.dart';
import 'package:ankr/core/alerts.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/view/rhythm_day.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';

const monday = '2026-12-14';

void main() {
  final gym = defaultRoutines.commitments.single;
  // Wake at 7:45 on weekdays, 9:00 on Saturday; the gym on Monday, Wednesday and Friday.
  final r = defaultRoutines.copyWith(
    wake: defaultRoutines.wake.copyWith(
      on: true,
      days: everyDay & ~(1 << 6),
      byDay: [null, null, null, null, null, 540, null],
    ),
    commitments: [gym.copyWith(days: 0x15)],
  );

  test('the strip shows each day\'s wake time and a dot for a commitment', () {
    final strip = dayStrip(r, '2026-12-14');
    expect(strip.map((d) => d.letters).join(), 'MoTuWeThFrSaSu');
    expect(strip.map((d) => d.wake), [
      '7:45',
      '7:45',
      '7:45',
      '7:45',
      '7:45',
      '9:00',
      'off',
    ]);
    expect(strip.map((d) => d.commitment), [
      true,
      false,
      true,
      false,
      true,
      false,
      false,
    ]);
  });

  test('a day lists its stops in time order, each opening its page', () {
    final stops = dayStops(r, defaultAlerts, '2026-12-14');
    expect(stops.map((s) => s.name), [
      'Wake up',
      'Getting ready',
      'Gym',
      'First meal',
      'Food nudges',
      'Going to bed',
      'Nudges stop',
    ]);
    expect(stops.first.time, '7:45 am');
    expect(stops.first.opens, const WakeStop());
    expect(stops[1].opens, CommitmentStop(gym.id));
    expect(stops[2].opens, CommitmentStop(gym.id));
    expect(stops[4].opens, const FoodStop());
    expect(stops[5].opens, isNull, reason: 'going to bed has no page');
    expect(stops.where((s) => s.strong).map((s) => s.name), ['Wake up', 'Gym']);
  });

  test('the get-ready stop is named after the routine it starts from', () {
    ({String name, String detail, bool routine}) ready(Routines r) {
      final stop = dayStops(r, defaultAlerts, '2026-12-14')[1];
      return (name: stop.name, detail: stop.detail, routine: stop.routine);
    }

    Routines withTasks(
      List<RoutineTask> tasks, [
      List<SharedRoutine>? shared,
    ]) => r.copyWith(
      commitments: [r.commitments.single.copyWith(tasks: tasks)],
      shared: shared,
    );
    final tasks = r.commitments.single.tasks;
    expect(ready(r), (
      name: 'Getting ready',
      detail: '2 steps, and 3 just for Gym',
      routine: true,
    ));
    expect(ready(withTasks(tasks.sublist(0, 2))), (
      name: 'Getting ready',
      detail: '2 steps before Gym',
      routine: true,
    ));
    expect(ready(withTasks(tasks.sublist(2))), (
      name: 'Get ready',
      detail: '3 steps before Gym',
      routine: false,
    ));
    final two = withTasks(
      [
        for (final t in tasks)
          t.id == 'bag'
              ? t.copyWith(link: const TaskLink(routineId: 'packing'))
              : t,
      ],
      [
        ...r.shared,
        const SharedRoutine(id: 'packing', name: 'Packing', tasks: []),
      ],
    );
    expect(ready(two), (
      name: 'Get ready',
      detail: 'Getting ready + Packing, and 2 just for Gym',
      routine: true,
    ));
  });

  test('a day without a wake alarm or the gym says so and leaves them out', () {
    final sunday = dayStops(r, defaultAlerts, '2026-12-20');
    expect(sunday.first.name, 'Wake up');
    expect(sunday.first.detail, 'No wake alarm this day');
    expect(sunday.map((s) => s.name), isNot(contains('Gym')));
    expect(dayStops(r, defaultAlerts, '2026-12-19').first.time, '9 am');
  });

  test('the first meal waits for a late wake-up (ADR 0053)', () {
    ({String time, String detail}) first(Routines r, String day) {
      final stops = dayStops(r, defaultAlerts, day);
      final stop = stops.singleWhere((s) => s.name == 'First meal');
      return (time: stop.time, detail: stop.detail);
    }

    // Up at 9 on Saturday: 9:30 still leaves half an hour.
    expect(first(r, '2026-12-19').time, '9:30 am');
    final late = r.copyWith(
      wake: r.wake.copyWith(dayTimes: {'2026-12-19': 10 * 60}),
    );
    expect(first(late, '2026-12-19'), (
      time: '10:30 am',
      detail: '30 min after waking up, then about every 3 hours',
    ));
    expect(first(late, '2026-12-18'), (
      time: '9:30 am',
      detail: 'Then about every 3 hours',
    ));
  });

  test('nudges off says Off and drops the stop time, but stays reachable', () {
    final off = dayStops(
      r,
      defaultAlerts.copyWith(nudgesOn: false),
      '2026-12-14',
    );
    final food = off.firstWhere((s) => s.name == 'Food nudges');
    expect(food.detail, 'Off');
    expect(food.opens, const FoodStop());
    expect(off.map((s) => s.name), isNot(contains('Nudges stop')));
  });

  test('commitments not on the day are listed below it with their days', () {
    expect(otherCommitments(r, 1), isEmpty);
    expect(otherCommitments(r, 2), [
      (id: gym.id, name: 'Gym', days: 'Mon, Wed, Fri'),
    ]);
  });

  group('Food nudges style', () {
    test('reads Alarm, Notification or Quiet from the channels', () {
      expect(foodStyle(defaultAlerts), AlertStyle.alarm);
      expect(
        foodStyle(withFoodStyle(defaultAlerts, AlertStyle.notification)),
        AlertStyle.notification,
      );
      expect(
        foodStyle(withFoodStyle(defaultAlerts, AlertStyle.quiet)),
        AlertStyle.quiet,
      );
    });

    test('Notification is the bar only; Quiet keeps nudges on Today', () {
      final card = withFoodStyle(defaultAlerts, AlertStyle.notification);
      expect(card.alarms.on, isFalse);
      expect(card.notifications.bar, isTrue);
      expect(card.notifications.popup, isFalse);
      final quiet = withFoodStyle(defaultAlerts, AlertStyle.quiet);
      expect(quiet.nudgesOn, isTrue);
      expect(quiet.alarms.on, isFalse);
      expect(quiet.notifications.bar, isFalse);
      expect(quiet.notifications.popup, isFalse);
      final back = withFoodStyle(quiet, AlertStyle.alarm);
      expect(back.alarms.on, isTrue);
    });
  });

  group('permissions on the main page', () {
    const none = <String>{};
    const all = {'notifications', 'overlay', 'fullscreen', 'exact'};

    test('lists what any ringing stop needs, in asking order', () {
      expect(missingPermissions(r, defaultAlerts, none), [
        PhonePermission.notifications,
        PhonePermission.overlay,
        PhonePermission.fullscreen,
      ]);
      expect(missingPermissions(r, defaultAlerts, all), isEmpty);
      expect(missingPermissions(r, defaultAlerts, {'notifications'}), [
        PhonePermission.overlay,
        PhonePermission.fullscreen,
      ]);
    });

    test('notification-style and quiet stops need less', () {
      final cards = r.copyWith(
        wake: r.wake.copyWith(style: AlertStyle.notification),
        commitments: [
          for (final c in r.commitments)
            c.copyWith(style: AlertStyle.notification),
        ],
      );
      final food = withFoodStyle(defaultAlerts, AlertStyle.notification);
      expect(missingPermissions(cards, food, none), [
        PhonePermission.notifications,
      ]);
      final quiet = cards.copyWith(
        wake: cards.wake.copyWith(style: AlertStyle.quiet),
        commitments: [
          for (final c in cards.commitments)
            c.copyWith(style: AlertStyle.quiet),
        ],
      );
      expect(
        missingPermissions(
          quiet,
          withFoodStyle(defaultAlerts, AlertStyle.quiet),
          none,
        ),
        isEmpty,
      );
    });

    test('nothing off a phone or while paused', () {
      expect(missingPermissions(r, defaultAlerts, null), isEmpty);
      expect(
        missingPermissions(r.copyWith(paused: true), defaultAlerts, none),
        isEmpty,
      );
    });
  });

  group('just once (ADR 0043)', () {
    Routines withMovie(Commitment movie) =>
        r.copyWith(commitments: [...r.commitments, movie]);

    test('a ring on its day, with its own stops, and gone after', () {
      final x = withMovie(movie());
      expect(dayStrip(x, monday).map((d) => d.once), [
        false,
        true,
        false,
        false,
        false,
        false,
        false,
      ]);
      expect(dayStrip(x, monday)[1].commitment, isFalse);
      final stops = dayStops(x, defaultAlerts, '2026-12-15');
      expect(
        [
          for (final s in stops)
            if (s.opens == const CommitmentStop('movie')) s,
        ].map((s) => (s.time, s.name, s.detail, s.once)),
        [
          ('2:12 pm', 'Getting ready', '3 steps · Alarm', false),
          ('2:25 pm', 'Head out', '30 min trip', false),
          ('3 pm', 'Movie', 'Goes away by itself after', true),
        ],
      );
      expect(
        dayStops(x, defaultAlerts, '2026-12-22').map((s) => s.name),
        isNot(contains('Movie')),
      );
    });

    test('that day only: the gym is crossed out, the wake alarm earlier', () {
      final x = withMovie(
        movie(date: '2026-12-16', skips: [gym.id], wakeMinutes: 400),
      );
      final day = dayStops(x, defaultAlerts, '2026-12-16');
      final off = day.singleWhere((s) => s.name == 'Gym');
      expect((off.off, off.detail), (true, 'Not this Wednesday'));
      expect(day.first.detail, 'Just this Wednesday. Usually 7:45');
      expect((day.first.time, day.first.once), ('6:40 am', true));
      final next = dayStops(x, defaultAlerts, '2026-12-23');
      expect(next.singleWhere((s) => s.name == 'Gym').off, isFalse);
      expect(next.first.time, '7:45 am');
    });

    test('past the strip it is listed under Later on, not as another', () {
      final x = withMovie(movie(date: '2026-12-31'));
      expect(laterOn(x, monday), [
        (
          id: 'movie',
          date: 'Dec 31',
          name: 'Movie',
          when: 'Thursday at 3:00 pm',
        ),
      ]);
      expect(laterOn(withMovie(movie()), monday), isEmpty);
      expect(otherCommitments(x, 2).map((c) => c.id), [gym.id]);
    });
  });
}
