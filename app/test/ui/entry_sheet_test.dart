// Seam: the day sheet on Looking back (lib/ui/entry_sheet.dart), as a widget with motion on (the
// page tests run with reduced motion). Proves a sideways swipe crosses into the next log and
// fades its text in, a flick down closes even when short, and a short slow drag springs back.

import 'package:ankr/core/local_time.dart';
import 'package:ankr/ui/entry_sheet.dart';
import 'package:ankr/view/days.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../view/today_test.dart' show dayView, log, monday, zone;

void main() {
  initTimeZones();

  final day = dayView(monday, [
    log('2026-12-14T09:40', note: 'After the gym.'),
    log('2026-12-14T12:10', photos: 2),
  ]);

  Future<List<String>> pump(WidgetTester tester) async {
    final calls = <String>[];
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, 860)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: EntrySheet(
            sheet: buildDaySheet(day, '$monday-e0', zone),
            onClosing: () => calls.add('closing'),
            onClose: () => calls.add('closed'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('a swipe crosses into the next log', (tester) async {
    await pump(tester);
    expect(find.text('After the gym.'), findsOneWidget);
    expect(find.bySemanticsLabel('Photo 1 of 3'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('After the gym.'), findsNothing);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.bySemanticsLabel('Photo 2 of 3'), findsOneWidget);
  });

  testWidgets('a short slow drag springs back; a flick down closes', (
    tester,
  ) async {
    final calls = await pump(tester);
    await tester.timedDrag(
      find.text('Breakfast'),
      const Offset(0, 60),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(calls, isEmpty);

    await tester.fling(find.text('Breakfast'), const Offset(0, 60), 1500);
    await tester.pumpAndSettle();
    expect(calls, ['closing', 'closed']);
  });
}
