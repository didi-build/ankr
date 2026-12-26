// Seam: the get-ready checklist's numbers (lib/view/get_ready.dart), pure: minutes until the
// start, each open task's risk, ahead or behind, and the finish line.

import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/view/get_ready.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  const start = 1000 * 60000;
  int minutesBefore(int m) => start - m * 60000;

  test('minutes until the start round up, and count late below zero', () {
    expect(minutesUntil(start, minutesBefore(30)), 30);
    expect(minutesUntil(start, minutesBefore(30) + 1000), 30);
    expect(minutesUntil(start, start), 0);
    expect(minutesUntil(start, start + 4 * 60000 + 5000), -4);
  });

  test('ahead and behind come from the open tasks only', () {
    final run = gymRun(
      startAt: start,
      statuses: {'teeth': ReadyStatus.done, 'water': ReadyStatus.skipped},
    );
    // Open: 5 + 5 + 10 = 20.
    expect(GetReadyView(run, minutesBefore(28)).paceLabel, '8 min ahead');
    final behind = GetReadyView(run, minutesBefore(14));
    expect(behind.behind, isTrue);
    expect(behind.paceLabel, '6 min behind');
  });

  test('each open task is fits, would not finish, or would not be reached', () {
    final run = gymRun(
      startAt: start,
      statuses: {'teeth': ReadyStatus.done, 'water': ReadyStatus.skipped},
    );
    final view = GetReadyView(run, minutesBefore(9));
    final byId = {for (final t in run.tasks) t.id: view.riskOf(t)};
    expect(byId['clothes'], TaskRisk.fits);
    expect(byId['bag'], TaskRisk.wontFinish);
    expect(byId['out'], TaskRisk.wontReach);
    expect(byId['teeth'], TaskRisk.fits, reason: 'done tasks have no colour');
  });

  test('the arrival band counts down, then counts late', () {
    final run = gymRun(startAt: start);
    expect(GetReadyView(run, minutesBefore(12)).arrivalLeft(), '12 MIN LEFT');
    expect(GetReadyView(run, start + 4 * 60000).arrivalLeft(), '4 MIN LATE');
  });

  group('with a trip (ADR 0043)', () {
    ReadyRun trip({int? leftAt, bool oneTime = true}) => gymRun(
      startAt: start,
      leaveAt: minutesBefore(35),
      leftAt: leftAt,
      oneTime: oneTime,
      statuses: {'teeth': ReadyStatus.done, 'water': ReadyStatus.skipped},
    );

    test('it counts down to leaving, and the steps race that', () {
      final view = GetReadyView(trip(), minutesBefore(55));
      expect((view.minutesLeft, view.unit), (20, 'until you leave'));
      expect(view.paceLabel, 'Right on time');
      expect(GetReadyView(trip(), minutesBefore(50)).paceLabel, '5 min behind');
      final late = GetReadyView(trip(), minutesBefore(32));
      expect((late.minutesLeft, late.unit), (-3, 'past leaving'));
    });

    test('once left, it counts to the start and is ahead by leaving early', () {
      final left = trip(leftAt: minutesBefore(39));
      final view = GetReadyView(left, minutesBefore(20));
      expect((view.minutesLeft, view.unit), (20, 'until it starts'));
      expect(view.paceLabel, '4 min ahead', reason: 'open steps are behind it');
      final late = GetReadyView(left, start + 3 * 60000);
      expect((late.unit, late.paceLabel), ('past the start', '3 min behind'));
      expect(
        GetReadyView(
          trip(leftAt: minutesBefore(35), oneTime: false),
          minutesBefore(20),
        ).unit,
        'until gym',
      );
    });
  });

  group('against a time, right away (ADR 0044)', () {
    test('to be ready: down to the time, then past it', () {
      final run = gymRun(
        startAt: start,
        aim: ReadyAim.ready,
        statuses: {'teeth': ReadyStatus.done, 'water': ReadyStatus.skipped},
      );
      final view = GetReadyView(run, minutesBefore(20));
      expect((view.minutesLeft, view.unit), (20, 'left to get ready'));
      expect(view.paceLabel, 'Right on time');
      expect(GetReadyView(run, start + 60000).unit, 'past the time');
      expect((run.doneCount, run.total), (1, 4), reason: 'one was left out');
    });

    test('to be there: down to leaving, then to being due', () {
      ReadyRun run({int? leftAt}) => gymRun(
        startAt: start,
        aim: ReadyAim.there,
        leaveAt: minutesBefore(15),
        leftAt: leftAt,
      );
      expect(GetReadyView(run(), minutesBefore(20)).unit, 'until you leave');
      expect(
        GetReadyView(run(leftAt: minutesBefore(16)), minutesBefore(10)).unit,
        'until you’re due',
      );
    });

    test('the finish says how early, and never late', () {
      String line(ReadyAim aim, int at) =>
          GetReadyView.aimedLine(aim, '2:28', start, at);
      expect(
        line(ReadyAim.ready, minutesBefore(2)),
        'Ready at 2:28, 2 min early.',
      );
      expect(line(ReadyAim.there, start), 'Arrived 2:28, right on time.');
      expect(line(ReadyAim.there, start + 3 * 60000), 'Arrived 2:28.');
    });
  });

  test('the finish line says how early or late', () {
    expect(
      GetReadyView.arrivedLine('8:14', start, minutesBefore(16)),
      'Arrived 8:14, 16 min early.',
    );
    expect(
      GetReadyView.arrivedLine('8:30', start, start),
      'Arrived 8:30, right on time.',
    );
    expect(
      GetReadyView.arrivedLine('8:33', start, start + 3 * 60000),
      'Arrived 8:33, 3 min late.',
    );
  });
}
