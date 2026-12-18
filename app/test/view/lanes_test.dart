// Seam: where logs sit on a Days strip (pure, lib/view/lanes.dart). The same cases as the web's
// test/rhythm-helpers.test.ts "placeLogs".

import 'package:ankr/view/lanes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const w = 326.0;

  test('keeps every dot at its true time, 6 am at the left and 2 am at the '
      'right', () {
    expect(dotX(6, w), 5);
    expect(dotX(26, w), w - 5);
    expect(dotX(16, w), w / 2);
  });

  test('alternates logs above and below the line', () {
    expect(placeLogs([9, 12, 15, 18, 21], w).map((p) => p.lane), [
      Lane.above,
      Lane.below,
      Lane.above,
      Lane.below,
      Lane.above,
    ]);
  });

  test('leaves spread-out photos right over their dots', () {
    for (final p in placeLogs([9, 13, 22, 23.2], w)) {
      expect(p.itemX, closeTo(p.dotX, 1e-9));
    }
  });

  test('slides close photos on the same side apart, leaving the dots where '
      'they are', () {
    // 2:05, 2:50 and 3:30 pm after a 12:10 lunch: 12:10 and 2:50 share the top side.
    const hours = [12.17, 14.08, 14.83, 15.5];
    final places = placeLogs(hours, w);
    for (final (i, p) in places.indexed) {
      expect(p.dotX, closeTo(dotX(hours[i], w), 1e-9));
    }
    for (final lane in Lane.values) {
      final xs = [
        for (final p in places)
          if (p.lane == lane) p.itemX,
      ];
      for (var i = 1; i < xs.length; i++) {
        expect(xs[i] - xs[i - 1], greaterThanOrEqualTo(minGap));
      }
    }
    expect(places[2].itemX, greaterThan(places[2].dotX));
  });

  test(
    'keeps photos inside the strip near 2 am, pulling earlier ones back',
    () {
      final places = placeLogs([25, 25.5, 25.8, 26], w);
      for (final p in places) {
        expect(p.itemX, greaterThanOrEqualTo(19));
        expect(p.itemX, lessThanOrEqualTo(w - 19));
      }
      expect(places[2].itemX - places[0].itemX, greaterThanOrEqualTo(minGap));
    },
  );
}
