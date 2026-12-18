// Unit and widget seams for the splash: the tide's maths (src/app/splash.ts's tests in Dart) and
// the overlay leaving only once the first screen is ready.

import 'package:ankr/splash/splash.dart';
import 'package:ankr/splash/tide.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the goal creeps toward its ceiling while loading, and is the top once ready', () {
    expect(tideGoal(screenReady: false, sinceStartMs: 0), 0.55);
    final later = tideGoal(screenReady: false, sinceStartMs: 5000);
    expect(later, greaterThan(0.8));
    expect(later, lessThan(0.88));
    expect(tideGoal(screenReady: true, sinceStartMs: 0), 1);
  });

  test('the follow glides up, never overshoots and never falls back', () {
    Tide tide = (level: 0, speed: 0);
    var previous = 0.0;
    for (var i = 0; i < 200; i++) {
      tide = followTide(tide, 0.6, followLoadingS, 1 / 60);
      expect(tide.level, greaterThanOrEqualTo(previous));
      expect(tide.level, lessThanOrEqualTo(0.6));
      previous = tide.level;
    }
    expect(tide.level, closeTo(0.6, 0.01));
    expect(followTide(tide, 0.2, followLoadingS, 1 / 60).level, tide.level);
  });

  testWidgets('waits for the first screen, then the tide finishes it', (
    tester,
  ) async {
    final ready = ValueNotifier(false);
    var done = false;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Splash(ready: ready, onDone: () => done = true),
      ),
    );
    expect(find.text('Anchor your day'), findsOneWidget);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(done, isFalse, reason: 'still loading after 2 s');
    ready.value = true;
    for (var i = 0; i < 120 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(done, isTrue);
  });

  testWidgets('gives up waiting after 8 s', (tester) async {
    final ready = ValueNotifier(false);
    var done = false;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Splash(ready: ready, onDone: () => done = true),
      ),
    );
    for (var i = 0; i < 600 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(done, isTrue);
  });
}
