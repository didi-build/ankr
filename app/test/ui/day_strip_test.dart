// Seam: an opened item on a day strip (lib/ui/day_strip.dart, lib/ui/inline_pager.dart), as a
// widget with motion on (the page tests run with reduced motion). Proves a tap grows the card, a
// swipe and a tap on another tile both land on the right item, and what opens low on the page
// scrolls clear of the nav.

import 'package:ankr/core/local_time.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/shell/nav_bar.dart';
import 'package:ankr/ui/day_strip.dart';
import 'package:ankr/view/days.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show pressLabelled;
import '../view/today_test.dart' show dayView, log, monday, zone;

void main() {
  initTimeZones();

  final breakfast = log('2026-12-14T09:40', note: 'After the gym.');
  final lunch = log('2026-12-14T12:10', note: 'Soup.', photos: 2);
  final snack = log('2026-12-14T16:00', note: 'An apple.');

  Future<void> pump(
    WidgetTester tester,
    DayView day, {
    double above = 0,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 20 + navBarHeight),
            children: [
              SizedBox(height: above),
              DayStrip(day: buildStrips([day], monday, zone, 300).single),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens, moves by swipe and by tap, and closes', (tester) async {
    await pump(tester, dayView(monday, [breakfast, lunch, snack]));
    final closed = tester.getSize(find.byType(DayStrip)).height;
    await tester.tap(pressLabelled('Breakfast at 9:40'));
    await tester.pumpAndSettle();
    expect(find.text('After the gym.').hitTestable(), findsOneWidget);
    expect(
      tester.getSize(find.byType(DayStrip)).height,
      greaterThan(closed + 240),
    );

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Soup.').hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel('2 of 3'), findsOneWidget);

    // Two pages away, sliding past the one between.
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    await tester.tap(pressLabelled('Afternoon snack at 4:00'));
    await tester.pumpAndSettle();
    expect(find.text('An apple.').hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel('3 of 3'), findsOneWidget);

    await tester.tap(pressLabelled('Afternoon snack at 4:00'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(DayStrip)).height, closed);
  });

  testWidgets('scrolls what opened low on the page clear of the nav', (
    tester,
  ) async {
    await pump(tester, dayView(monday, [breakfast]), above: 560);
    await tester.tap(pressLabelled('Breakfast at 9:40'));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text('After the gym.')).dy,
      lessThan(860 - navBarHeight),
    );
  });
}
