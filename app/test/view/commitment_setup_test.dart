// Unit seam: the set-up page's rules (lib/view/commitment_setup.dart, ADR 0043), pure: the plan
// worked backwards, what each tap may do, how it sits with the day's gym and wake alarm, and what
// is saved. The page itself is tested in test/screens/commitment_setup_test.dart.

import 'package:ankr/core/routines.dart';
import 'package:ankr/view/commitment_setup.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';
import '../support/meals.dart';

void main() {
  // Monday 2026-12-14, 2:22 pm. The gym is on every day, the wake alarm at 7:45.
  const now = (day: '2026-12-14', minutes: 14 * 60 + 22);
  const tomorrow = '2026-12-15';
  final gym = defaultRoutines.commitments.single.copyWith(days: everyDay);
  final r = defaultRoutines.copyWith(
    wake: defaultRoutines.wake.copyWith(on: true),
    commitments: [gym],
  );
  SetupDraft fresh({String day = tomorrow, bool weekly = false}) =>
      SetupDraft.fresh(
        r,
        id: 'new',
        day: day,
        now: now,
        meals: noMeals,
        weekly: weekly,
      );

  test('works backwards: there early, the trip, the steps, the alarm', () {
    final d = fresh();
    expect(d.ready, isTrue);
    final steps = taskMinutes(d.tasks.map((t) => t.minutes));
    expect(d.leaveAt, 15 * 60 - 35);
    expect(d.ringAt, d.leaveAt - steps);
    final more = d.tripBy(15, now)!.addStep('x', 'a shower', now)!;
    expect(more.ringAt, d.ringAt - 20);
    expect(more.ownSteps.single.name, 'A shower');
    expect(d.withReady(r, false, now)!.ringAt, d.leaveAt);
  });

  test('a new one opens on today, and from 5 pm on tomorrow', () {
    expect(firstDay(now), now.day);
    expect(firstDay((day: now.day, minutes: 60)), now.day);
    expect(firstDay((day: now.day, minutes: 17 * 60 - 1)), now.day);
    expect(firstDay((day: now.day, minutes: 17 * 60)), tomorrow);
  });

  test('today: starts with time for every step, or says it rings now', () {
    final d = fresh(day: now.day);
    expect(d.ringAt, greaterThanOrEqualTo(now.minutes));
    expect(d.startMinutes, 15 * 60 + 15);
    expect(d.ringLine(now).when, 'Alarm rings today');
    final soon = d.at(15 * 60, now);
    expect(soon.ringAt, lessThan(now.minutes));
    expect(soon.ringLine(now).time, 'right away');
    expect(soon.ringClock(now), 'now');
    expect(fresh().at(15 * 60, now).ringClock(now), '2:17');
  });

  test('today: never a start there is no time to get to', () {
    final d = fresh(day: now.day);
    expect(d.leaveAt, greaterThanOrEqualTo(now.minutes));
    expect(d.at(8 * 60, now).startMinutes, d.earliest(now));
    expect(d.startMinutes % 15, 0);
    expect(d.at(15 * 60, now).tripBy(240, now), isNull);
    const late = (day: '2026-12-14', minutes: 23 * 60 + 40);
    expect(fresh().on(late.day, late), isNull);
  });

  test('an alarm never falls on the day before', () {
    final early = fresh().at(0, now);
    expect(early.ringAt, greaterThanOrEqualTo(0));
    expect(early.tripBy(60, now), isNull);
  });

  test('saved for one day only, without the ones gone by', () {
    final old = movie(date: '2026-12-10');
    final next = fresh()
        .named(' movie night ')
        .saveIn(r.copyWith(commitments: [gym, old]), now)!;
    expect(next.commitments.map((c) => c.id), ['gym', 'new']);
    final c = next.commitments.last;
    expect((c.name, c.date, c.days), ('Movie night', tomorrow, 0));
    expect(c.skips, isEmpty);
    expect(c.wakeMinutes, isNull);
    expect(fresh().saveIn(r, now)!.commitments.last.name, unnamed);
    final weekly = fresh(weekly: true).saveIn(r, now)!.commitments.last;
    expect((weekly.date, weekly.days), (null, 1 << 1));
  });

  test('the gym that day: both fit, or they overlap, or it is off', () {
    AlsoCommitment also(SetupDraft d) =>
        AlsoThatDay(d, r, now).commitments.single;
    final d = fresh();
    expect(also(d).text, startsWith('Both fit. Go or don’t'));
    expect(also(d).title, 'Gym, 8:30 to 9:30');
    expect(also(d.at(10 * 60, now)).text, startsWith('These overlap'));
    expect(also(d.at(6 * 60, now)).text, 'Both fit. The gym comes after.');
    final off = d.skipping('gym', true);
    expect(also(off).text, 'Off this Tuesday only. Its alarm won’t ring.');
    expect(also(off).drop, 'No gym Tue');
    expect(off.saveIn(r, now)!.commitments.last.skips, ['gym']);
    expect(
      off.on('2026-12-16', now)!.saveIn(r, now)!.commitments.last.skips,
      isEmpty,
      reason: 'another day has its own gym',
    );
    expect(AlsoThatDay(fresh(weekly: true), r, now).isEmpty, isTrue);
  });

  test('before the wake alarm, it offers an earlier one for that day', () {
    final early = fresh().at(8 * 60, now);
    final wake = AlsoThatDay(early, r, now).wake!;
    expect(wake.title, 'Your wake alarm is at 7:45');
    expect(wake.earlier, lessThanOrEqualTo(early.ringAt - 15));
    expect(early.saveIn(r, now)!.commitments.last.wakeMinutes, isNull);
    expect(
      early.wakingEarlier(true).saveIn(r, now)!.commitments.last.wakeMinutes,
      wake.earlier,
    );
    expect(AlsoThatDay(fresh(), r, now).wake, isNull);
    final none = r.copyWith(wake: r.wake.copyWith(on: false));
    expect(AlsoThatDay(early, none, now).wake!.title, 'No wake alarm that day');
  });

  test('changing one starts from what it is', () {
    final d = SetupDraft.of(movie(skips: ['gym']), meals: noMeals);
    expect((d.isNew, d.action(now.day)), (false, 'Save'));
    expect(d.skips, {'gym'});
    final x = r.copyWith(commitments: [gym, movie()]);
    final next = d.startBy(1, now).saveIn(x, now)!;
    expect(next.commitments, hasLength(2));
    expect(next.commitments.last.startMinutes, 15 * 60 + 15);
  });

  test('says when in words', () {
    final d = fresh();
    expect(d.dayLine(now.day), 'Tomorrow, Tuesday Dec 15');
    expect(d.action(now.day), 'Set for tomorrow');
    expect(d.saved(now.day), 'Set for tomorrow at 3:00');
    expect(d.ringLine(now).when, 'Alarm rings tomorrow');
    expect(d.on('2026-12-16', now)!.action(now.day), 'Set for Wednesday');
    expect(d.on('2026-12-31', now)!.action(now.day), 'Set for Dec 31');
    expect(fresh(weekly: true).dayLine(now.day), 'Every Tuesday');
  });
}
