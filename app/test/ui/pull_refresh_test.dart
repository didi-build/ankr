// Seam: pull to refresh (lib/ui/pull_refresh.dart), as a widget over a bouncing list. Proves a
// long pull from the top refreshes once and a short one doesn't; the threshold maths is pure.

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
}
