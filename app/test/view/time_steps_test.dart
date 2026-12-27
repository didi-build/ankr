// Unit seam: the times a sheet's − and + reach (lib/view/time_steps.dart).

import 'package:ankr/view/time_steps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('later today: quarters, never a start whose alarm is already past', () {
    // 14:22 with 22 min of getting ready: 14:45 is the first that can still ring.
    const steps = TimeSteps.later(now: 14 * 60 + 22, lead: 22);
    expect(steps.start(), 15 * 60 + 30);
    expect(steps.later(15 * 60 + 30), 15 * 60 + 45);
    expect(steps.earlier(15 * 60 + 30), 15 * 60 + 15);
    expect(steps.earlier(14 * 60 + 50), 14 * 60 + 45);
    expect(steps.earlier(14 * 60 + 45), 14 * 60 + 45);
    expect(steps.start(17 * 60 + 30), 17 * 60 + 30);
    expect(steps.later(23 * 60 + 50), 23 * 60 + 55);
  });

  test('late at night there is nothing left to pick', () {
    expect(const TimeSteps.later(now: 23 * 60 + 40, lead: 22).any, isFalse);
  });

  test('earlier today: from now back in fives, never ahead of now', () {
    const steps = TimeSteps.past(now: 14 * 60 + 22);
    expect(steps.start(), 14 * 60 + 22);
    expect(steps.earlier(14 * 60 + 22), 14 * 60 + 20);
    expect(steps.earlier(14 * 60 + 20), 14 * 60 + 15);
    expect(steps.later(14 * 60 + 20), 14 * 60 + 22);
    expect(steps.earlier(0), 0);
  });

  test('a list already running: any time from now on, in fives', () {
    const steps = TimeSteps.soon(now: 14 * 60 + 22);
    expect(steps.later(14 * 60 + 42), 14 * 60 + 45);
    expect(steps.earlier(14 * 60 + 42), 14 * 60 + 40);
    expect(steps.earlier(14 * 60 + 24), 14 * 60 + 23);
  });
}
