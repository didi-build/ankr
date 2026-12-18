// Seam: the pure rule behind Add's tappable time (lib/view/time_pick.dart), with the same cases
// as the web's test/app-time-pick.test.ts.

import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/types.dart';
import 'package:ankr/view/time_pick.dart';
import 'package:flutter_test/flutter_test.dart';

const zone = 'America/Toronto';

int at(int day, int hour, [int minute = 0]) => zonedTimeToUtc(
  LocalParts(year: 2026, month: 12, day: day, hour: hour, minute: minute),
  zone,
);

PickedTime pick(int hour, int minute, int now) =>
    pickTime(hour, minute, now, zone, defaultDayCutoffMinutes);

void main() {
  initTimeZones();

  test('reads an earlier time today as today', () {
    expect(pick(12, 30, at(15, 17, 52)), Picked(at(15, 12, 30)));
  });

  test('keeps now itself', () {
    expect(pick(17, 52, at(15, 17, 52)), Picked(at(15, 17, 52)));
  });

  test('reads a later clock time just after midnight as last night, the same '
      'app day', () {
    expect(pick(23, 40, at(16, 0, 20)), Picked(at(15, 23, 40)));
  });

  test('refuses a time that would be yesterday’s app day', () {
    expect(pick(23, 40, at(15, 17, 52)), const Refused(PickRefused.otherDay));
    expect(pick(4, 30, at(15, 17, 52)), const Refused(PickRefused.otherDay));
  });

  test('refuses what isn’t a time', () {
    expect(pick(25, 0, at(15, 17)), const Refused(PickRefused.invalid));
  });
}
