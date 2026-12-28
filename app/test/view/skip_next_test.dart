// Unit seam: skipping the next one of something weekly (lib/view/skip_next.dart, ADR 0049): which
// date it is, that only that date is off, and the words. Holding a stop is tested in
// test/screens/settings_page_test.dart.

import 'package:ankr/core/alerts.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/view/rhythm_day.dart';
import 'package:ankr/view/skip_next.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';

const monday = '2026-12-14';
const tuesday = '2026-12-15';

void main() {
  // Wake at 7:45 every day, the gym at 8:30 every day (its alarm at 8:00).
  final r = defaultRoutines.copyWith(
    wake: defaultRoutines.wake.copyWith(on: true),
    commitments: [defaultRoutines.commitments.single.copyWith(days: everyDay)],
  );
  Commitment gym(Routines r) => r.commitments.first;
  const early = (day: monday, minutes: 6 * 60);
  const noon = (day: monday, minutes: 12 * 60);

  test('it is the shown day, or a week on once today’s has rung', () {
    expect(nextWake(r, tuesday, noon)!.day, tuesday);
    expect(nextWake(r, monday, early)!.day, monday);
    expect(nextWake(r, monday, noon)!.day, '2026-12-21');
    expect(
      nextCommitment(r, gym(r), monday, (day: monday, minutes: 479))!.day,
      monday,
    );
    expect(
      nextCommitment(r, gym(r), monday, (day: monday, minutes: 480))!.day,
      '2026-12-21',
    );
  });

  test('the gym is off that date only, and brought back the same way', () {
    final next = nextCommitment(r, gym(r), tuesday, noon)!;
    expect(next, (day: tuesday, skipped: false, back: '2026-12-22'));
    final skipped = toggleCommitmentSkip(r, 'gym', next, monday)!;
    expect(commitmentsOn(skipped, tuesday), isEmpty);
    expect(commitmentsOn(skipped, '2026-12-22'), hasLength(1));
    expect(commitmentsOn(skipped, '2026-12-16'), hasLength(1));
    expect(wakesOn(skipped, tuesday), isTrue);

    final again = nextCommitment(skipped, gym(skipped), tuesday, noon)!;
    expect(again.skipped, isTrue);
    final back = toggleCommitmentSkip(skipped, 'gym', again, monday)!;
    expect(gym(back).offDays, isEmpty);
  });

  test('the wake alarm is skipped on its own, and days gone by drop off', () {
    final before = r.copyWith(
      wake: r.wake.copyWith(offDays: const ['2026-12-07', '2026-12-16']),
    );
    final next = nextWake(before, tuesday, noon)!;
    final skipped = toggleWakeSkip(before, next, monday)!;
    expect(skipped.wake.offDays, ['2026-12-16', tuesday]);
    expect(wakesOn(skipped, tuesday), isFalse);
    expect(commitmentsOn(skipped, tuesday), hasLength(1));
  });

  test('today skipped can still be brought back later that day', () {
    final skipped = toggleWakeSkip(r, nextWake(r, monday, early)!, monday)!;
    expect(nextWake(skipped, monday, noon), (
      day: monday,
      skipped: true,
      back: '2026-12-21',
    ));
  });

  test(
    'nothing to skip where it is not on, or something just once decides',
    () {
      final weekdays = r.copyWith(
        wake: r.wake.copyWith(days: 0x1f),
        commitments: [gym(r).copyWith(days: 0x1f)],
      );
      expect(nextWake(weekdays, '2026-12-19', noon), isNull);
      expect(
        nextCommitment(weekdays, gym(weekdays), '2026-12-19', noon),
        isNull,
      );
      final trip = r.copyWith(
        commitments: [
          gym(r),
          movie(skips: ['gym'], wakeMinutes: 400),
        ],
      );
      expect(nextWake(trip, tuesday, noon), isNull);
      expect(nextCommitment(trip, gym(trip), tuesday, noon), isNull);
      expect(
        nextCommitment(trip, trip.commitments.last, tuesday, noon),
        isNull,
      );
    },
  );

  test('the sheet says when it is back and what else still rings', () {
    final next = nextCommitment(r, gym(r), tuesday, noon)!;
    expect(skipWords(r, gym(r), next), (
      when: 'Tuesday, Dec 15',
      text:
          'No alarm and no getting ready, that day only. It’s back by itself '
          'on Tuesday, Dec 22. Your wake alarm still rings.',
      action: 'Skip Tue, Dec 15',
      said: 'Gym skipped on Dec 15',
    ));
    expect(
      skipWords(r, null, nextWake(r, tuesday, noon)!).text,
      'No wake alarm, that day only. It’s back by itself on Tuesday, Dec 22. '
      'Your gym alarm still rings.',
    );
    final off = toggleCommitmentSkip(r, 'gym', next, monday)!;
    expect(
      skipWords(off, null, nextWake(off, tuesday, noon)!).text,
      isNot(contains('still')),
    );
  });

  test('My rhythm crosses it out on the day, and says so under today’s', () {
    var x = toggleCommitmentSkip(
      r,
      'gym',
      nextCommitment(r, gym(r), tuesday, noon)!,
      monday,
    )!;
    x = toggleWakeSkip(x, nextWake(x, tuesday, noon)!, monday)!;
    final stops = dayStops(x, defaultAlerts, tuesday, now: noon);
    expect(
      [
        for (final s in stops)
          if (s.off) (s.time, s.name, s.detail),
      ],
      [
        ('7:45 am', 'Wake up', 'Skipped. Back Tue, Dec 22'),
        ('8:30 am', 'Gym', 'Skipped. Back Tue, Dec 22'),
      ],
    );
    expect(stops.map((s) => s.name), isNot(contains('Getting ready')));
    final chip = dayStrip(x, monday)[1];
    expect((chip.wake, chip.commitment), ('off', false));

    final later = toggleCommitmentSkip(
      r,
      'gym',
      nextCommitment(r, gym(r), monday, noon)!,
      monday,
    )!;
    final today = dayStops(later, defaultAlerts, monday, now: noon);
    final row = today.singleWhere((s) => s.name == 'Gym');
    expect((row.off, row.detail), (false, 'Next one skipped, Dec 21'));
  });
}
