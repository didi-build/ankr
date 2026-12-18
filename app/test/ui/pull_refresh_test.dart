// Seam: pull to refresh (lib/ui/pull_refresh.dart), as a widget over a bouncing list. Proves a
// long pull from the top refreshes once and a short one doesn't, and that letting go moves the list
// smoothly (no jump back), to the rest height, then home; the threshold maths is pure.

import 'dart:async';

import 'package:ankr/ui/pull_refresh.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('progress grows to 1 at the threshold', () {
    expect(refreshProgress(-5), 0);
    expect(refreshProgress(36), 0.5);
    expect(refreshProgress(200), 1);
  });

  Future<List<int>> pump(WidgetTester tester) async {
    final calls = <int>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PullRefresh(
          onRefresh: () async => calls.add(calls.length),
          child: ListView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            children: [for (var i = 0; i < 5; i++) Text('row $i')],
          ),
        ),
      ),
    );
    return calls;
  }

  testWidgets('a long pull from the top refreshes; a short one does not', (
    tester,
  ) async {
    final calls = await pump(tester);
    await tester.drag(find.text('row 0'), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    await tester.drag(find.text('row 0'), const Offset(0, 400));
    // Letting go starts the spring back, which starts the refresh.
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls, [0]);
    // The arrow spins for at least its minimum time, then goes.
    await tester.pump(const Duration(milliseconds: refreshMinMs + 50));
    await tester.pumpAndSettle();
    expect(calls, [0]);
  });

  testWidgets(
    'letting go hands over smoothly: no jump, ease to rest, then home',
    (tester) async {
      final done = Completer<void>();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PullRefresh(
            onRefresh: () => done.future,
            child: ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              children: [for (var i = 0; i < 5; i++) Text('row $i')],
            ),
          ),
        ),
      );
      double top() => tester.getTopLeft(find.text('row 0')).dy;
      final arrow = find.byType(RotationTransition);
      double arrowTop() => tester.getTopLeft(arrow).dy;
      double turn() => tester.widget<RotationTransition>(arrow).turns.value % 1;
      final rest = top();

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('row 0')),
      );
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final pulled = top() - rest;
      expect(pulled, greaterThan(refreshAtPx));
      var lastArrow = arrowTop();
      var lastTurn = turn();
      await gesture.up();

      // Every frame after letting go: the list only ever moves up, a little at a time, and never
      // above the rest height while the refresh runs.
      var last = pulled;
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = top() - rest;
        expect(
          now,
          lessThanOrEqualTo(last + 0.5),
          reason: 'frame $i moved down',
        );
        expect(last - now, lessThan(40), reason: 'frame $i jumped');
        expect(
          now,
          greaterThanOrEqualTo(refreshHoldPx - 0.5),
          reason: 'frame $i',
        );
        last = now;
        // The arrow stays with the list and carries on turning; it never jumps to a new spot.
        expect(
          (arrowTop() - lastArrow).abs(),
          lessThan(40),
          reason: 'arrow frame $i',
        );
        // Forward or still, never a reset (a hair of rounding either way is fine).
        expect(
          (turn() - lastTurn + 0.01) % 1,
          lessThan(0.11),
          reason: 'turn frame $i',
        );
        lastArrow = arrowTop();
        lastTurn = turn();
      }
      expect(top() - rest, closeTo(refreshHoldPx, 1));

      done.complete();
      await tester.pump(const Duration(milliseconds: refreshMinMs));
      await tester.pumpAndSettle();
      expect(top(), rest);
      expect(find.byType(Opacity), findsNothing, reason: 'the arrow is gone');
    },
  );
}
