// Unit seam: changing just the next one of something weekly (lib/view/next_one.dart, ADR 0049,
// 0050): which date it is, that only that date is skipped or moved, and the words. Holding a stop
// is tested in test/screens/settings_page_test.dart.

import 'package:ankr/core/alerts.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/view/commitment_setup.dart' show DayAndMinute;
import 'package:ankr/view/next_one.dart';
import 'package:ankr/view/rhythm_day.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart';

const monday = '2026-12-14';
const tuesday = '2026-12-15';
const nextTuesday = '2026-12-22';

void main() {
  // Wake at 7:45 every day, the gym at 8:30 to 9:30 every day (its alarm at 8:00).
  final r = defaultRoutines.copyWith(
    wake: defaultRoutines.wake.copyWith(on: true),
    commitments: [defaultRoutines.commitments.single.copyWith(days: everyDay)],
  );
  const early = (day: monday, minutes: 6 * 60);
  const noon = (day: monday, minutes: 12 * 60);

  Commitment gym(Routines r) => r.commitments.first;
  NextOne wakeOn(Routines r, String day) => nextWake(r, day, noon)!;
  NextOne gymOn(Routines r, String day) =>
      nextCommitment(r, gym(r), day, noon)!;
  Routines wake(Routines r, String day, OneDay change) =>
      changeWake(r, wakeOn(r, day), change, monday)!;
  Routines gymTo(Routines r, String day, OneDay change) =>
      changeCommitment(r, 'gym', gymOn(r, day), change, monday)!;

  test('it is the shown day, or a week on once today’s has rung', () {
    expect(wakeOn(r, tuesday).day, tuesday);
    expect(nextWake(r, monday, early)!.day, monday);
    expect(wakeOn(r, monday).day, '2026-12-21');
    String gymAt(int minutes) =>
        nextCommitment(r, gym(r), monday, (day: monday, minutes: minutes))!.day;
    expect(gymAt(479), monday);
    expect(gymAt(480), '2026-12-21');
    // Moved to the evening, this morning's has not rung yet.
    final evening = r.copyWith(
      commitments: [
        gym(r).copyWith(dayTimes: const {monday: 18 * 60}),
      ],
    );
    expect(gymOn(evening, monday).day, monday);
  });

  group('skipped (ADR 0049)', () {
    test('the gym is off that date only, and brought back the same way', () {
      final skipped = gymTo(r, tuesday, const SkipIt());
      expect(commitmentsOn(skipped, tuesday), isEmpty);
      expect(commitmentsOn(skipped, nextTuesday), hasLength(1));
      expect(wakesOn(skipped, tuesday), isTrue);
      expect(gymOn(skipped, tuesday).skipped, isTrue);
      final back = gymTo(skipped, tuesday, const AsUsual());
      expect(gym(back).offDays, isEmpty);
    });

    test('the wake alarm on its own, and days gone by drop off', () {
      final before = r.copyWith(
        wake: r.wake.copyWith(
          offDays: const ['2026-12-07', '2026-12-16'],
          dayTimes: const {'2026-12-08': 500, '2026-12-17': 500},
        ),
      );
      final skipped = wake(before, tuesday, const SkipIt());
      expect(skipped.wake.offDays, ['2026-12-16', tuesday]);
      expect(skipped.wake.dayTimes, {'2026-12-17': 500});
      expect(wakesOn(skipped, tuesday), isFalse);
      expect(commitmentsOn(skipped, tuesday), hasLength(1));
    });

    test('today skipped can still be brought back later that day', () {
      final skipped = changeWake(
        r,
        nextWake(r, monday, early)!,
        const SkipIt(),
        monday,
      )!;
      final next = wakeOn(skipped, monday);
      expect((next.day, next.skipped), (monday, true));
    });
  });

  group('at another time (ADR 0050)', () {
    test('the gym moves with its alarm and its length, that date only', () {
      final moved = gymTo(r, tuesday, const MoveIt(600));
      final there = commitmentsOn(moved, tuesday).single;
      expect(
        (ringMinutes(there), there.startMinutes, there.endMinutes),
        (570, 600, 660),
      );
      expect(commitmentsOn(moved, nextTuesday).single.startMinutes, 510);
      expect(gymOn(moved, tuesday).moved, isTrue);
      expect(gym(gymTo(moved, tuesday, const AsUsual())).dayTimes, isEmpty);
      expect(
        gym(gymTo(moved, tuesday, const MoveIt(510))).dayTimes,
        isEmpty,
        reason: 'its usual time is no change',
      );
    });

    test('the wake alarm moves, that date only', () {
      final moved = wake(r, tuesday, const MoveIt(400));
      expect(wakeMinutesFor(moved, tuesday), 400);
      expect(wakeMinutesFor(moved, nextTuesday), 465);
      expect(dayStrip(moved, monday)[1].wake, '6:40');
    });

    test('a date is skipped or moved, never both', () {
      final skipped = gymTo(r, tuesday, const SkipIt());
      final moved = gymTo(skipped, tuesday, const MoveIt(600));
      expect(gym(moved).offDays, isEmpty);
      expect(commitmentsOn(moved, tuesday).single.startMinutes, 600);
      final again = gymTo(moved, tuesday, const SkipIt());
      expect(gym(again).dayTimes, isEmpty);
      expect(commitmentsOn(again, tuesday), isEmpty);
    });

    test('only times whose alarm can still ring are offered', () {
      NextOneSheet sheet(NextOne next, DayAndMinute now) =>
          NextOneSheet(r, gym(r), next, now);
      expect(sheet(gymOn(r, tuesday), noon).times.first, 30);
      final today = nextCommitment(r, gym(r), monday, early)!;
      expect(sheet(today, early).times.first, 6 * 60 + 31);
      expect(gymTo(r, tuesday, const MoveIt(23 * 60 + 55)), isNotNull);
    });
  });

  test(
    'nothing to change where it is not on, or something just once decides',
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

  test('the sheet says when it is usual again and what else rings', () {
    final sheet = NextOneSheet(r, gym(r), gymOn(r, tuesday), noon);
    expect(sheet.when, 'Tuesday, Dec 15');
    expect(sheet.usualLine, 'Usually 8:30 am');
    expect(
      sheet.foot,
      'As usual again on Tuesday, Dec 22. Your wake alarm stays as it is.',
    );
    expect(sheet.moveLine(600), 'Alarm rings at 9:30');
    expect(
      sheet.moveLine(480),
      'Alarm rings at 7:30, before your wake alarm at 7:45',
    );
    expect(sheet.said(const SkipIt()), 'Gym skipped on Dec 15');
    expect(sheet.said(const MoveIt(600)), 'Gym at 10:00 on Dec 15');
    expect(sheet.said(const AsUsual()), 'Gym as usual on Dec 15');

    final up = NextOneSheet(r, null, wakeOn(r, tuesday), noon);
    expect(up.foot, contains('Your gym alarm stays as it is.'));
    expect(up.moveLine(540), 'After your gym alarm at 8:00');
    expect(up.moveLine(420), 'Your wake alarm, just that day');
    final alone = gymTo(r, tuesday, const SkipIt());
    expect(
      NextOneSheet(alone, null, wakeOn(alone, tuesday), noon).foot,
      'As usual again on Tuesday, Dec 22.',
    );
  });

  test('My rhythm shows the change on its day, and under today’s', () {
    var x = gymTo(r, tuesday, const SkipIt());
    x = wake(x, tuesday, const SkipIt());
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

    var moved = gymTo(r, tuesday, const MoveIt(600));
    moved = wake(moved, tuesday, const MoveIt(400));
    expect(
      [
        for (final s in dayStops(moved, defaultAlerts, tuesday, now: noon))
          if (s.next != null) (s.time, s.name, s.once),
      ],
      [
        ('6:40 am', 'Wake up', true),
        ('9:30 am', 'Getting ready', false),
        ('10 am', 'Gym', true),
      ],
    );
    expect(
      dayStops(
        moved,
        defaultAlerts,
        tuesday,
        now: noon,
      ).singleWhere((s) => s.name == 'Gym').detail,
      'Usually 8:30',
    );

    (String, bool, String) today(OneDay change) {
      final later = gymTo(r, monday, change);
      final row = dayStops(
        later,
        defaultAlerts,
        monday,
        now: noon,
      ).singleWhere((s) => s.name == 'Gym');
      return (row.time, row.once, row.detail);
    }

    expect(today(const SkipIt()), (
      '8:30 am',
      false,
      'Next one skipped, Dec 21',
    ));
    expect(today(const MoveIt(600)), (
      '8:30 am',
      false,
      'Next one at 10:00, Dec 21',
    ));
  });
}
