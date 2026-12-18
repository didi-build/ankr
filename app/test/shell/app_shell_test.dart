// Widget seam: the frame (AppShell) with stand-in pages that count their own builds of state, so
// the tests can see which pages stay alive, which way pages move, and when the nav hides.

import 'package:ankr/links/app_links.dart';
import 'package:ankr/shell/app_shell.dart';
import 'package:ankr/shell/routes.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// A page that remembers taps, so a kept page shows the same count when it comes back.
class _Page extends StatefulWidget {
  const _Page(this.page);

  final AppPage page;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  int taps = 0;

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => taps++),
      // A scroll view, like the real pages: it has its own semantics, which broke when a page's
      // subtree moved under new parents as it changed roles.
      child: SingleChildScrollView(
        child: Column(
          children: [
            Text('${widget.page.name} $taps'),
            GestureDetector(
              onTap: () => shell.go(AppPage.settings),
              child: Text('open settings ${widget.page.name}'),
            ),
            GestureDetector(
              onTap: () => shell.setOverlay(true),
              child: Text('overlay ${widget.page.name}'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<GlobalKey<AppShellState>> _pump(
  WidgetTester tester, {
  AppLinkInbox? links,
  ValueChanged<AppLink>? onLink,
}) async {
  final key = GlobalKey<AppShellState>();
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // A real app around it, so the Android back gesture reaches the shell's PopScope.
  await tester.pumpWidget(
    MaterialApp(
      home: AppShell(
        key: key,
        links: links,
        onLink: onLink,
        pageBuilder: (context, page) => _Page(page),
      ),
    ),
  );
  return key;
}

Finder _nav(String label) => find.bySemanticsLabel(label);

void main() {
  testWidgets('a nudge link waiting at launch is the first page', (
    tester,
  ) async {
    final links = AppLinkInbox()..put(const AppLink(AppPage.add));
    final opened = <AppLink>[];
    final shell = await _pump(tester, links: links, onLink: opened.add);
    expect(shell.currentState!.current, AppPage.add);
    expect(opened, [const AppLink(AppPage.add)]);
    expect(links.hasLink, isFalse);
  });

  testWidgets('a nudge link while the app runs moves to its page', (
    tester,
  ) async {
    final links = AppLinkInbox();
    final opened = <AppLink>[];
    final shell = await _pump(tester, links: links, onLink: opened.add);
    expect(shell.currentState!.current, AppPage.today);

    links.put(const AppLink(AppPage.add));
    await tester.pumpAndSettle();
    expect(shell.currentState!.current, AppPage.add);

    links.put(const AppLink(AppPage.today, bedDay: '2026-12-17'));
    await tester.pumpAndSettle();
    expect(shell.currentState!.current, AppPage.today);
    expect(opened.last.bedDay, '2026-12-17');
  });

  testWidgets(
    'the nav moves between tabs, and Today keeps its state while away',
    (tester) async {
      final shell = await _pump(tester);
      await tester.tap(find.text('today 0'));
      await tester.pump();
      expect(find.text('today 1'), findsOneWidget);

      await tester.tap(_nav('Days'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('today 1'),
        findsOneWidget,
        reason: 'Today plays its exit',
      );
      await tester.pumpAndSettle();
      expect(shell.currentState!.current, AppPage.days);
      expect(find.text('today 1'), findsNothing, reason: 'parked out of view');

      await tester.tap(_nav('Today'));
      await tester.pumpAndSettle();
      expect(
        find.text('today 1'),
        findsOneWidget,
        reason: 'came back as it was',
      );
    },
  );

  testWidgets('Add lives only while in view', (tester) async {
    final shell = await _pump(tester);
    await tester.tap(_nav('Add a log'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('add 0'));
    await tester.pump();
    shell.currentState!.go(AppPage.today);
    await tester.pumpAndSettle();
    await tester.tap(_nav('Add a log'));
    await tester.pumpAndSettle();
    expect(find.text('add 0'), findsOneWidget, reason: 'a fresh Add');
  });

  testWidgets(
    'a long swipe left on Today lands on Days; a short one snaps back',
    (tester) async {
      final shell = await _pump(tester);
      await tester.timedDrag(
        find.text('today 0'),
        const Offset(-60, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      expect(shell.currentState!.current, AppPage.today);

      await tester.drag(find.text('today 0'), const Offset(-220, 0));
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.text('days 0'),
        findsOneWidget,
        reason: 'Days comes in beside Today',
      );
      await tester.pumpAndSettle();
      expect(shell.currentState!.current, AppPage.days);

      await tester.drag(find.text('days 0'), const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(shell.currentState!.current, AppPage.today);
    },
  );

  testWidgets('a swipe right on Today goes nowhere', (tester) async {
    final shell = await _pump(tester);
    await tester.drag(find.text('today 0'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(shell.currentState!.current, AppPage.today);
  });

  testWidgets(
    'Settings pushes in without the nav; back returns to the tab it came from',
    (tester) async {
      final shell = await _pump(tester);
      await tester.tap(_nav('Days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open settings days'));
      await tester.pumpAndSettle();
      expect(shell.currentState!.current, AppPage.settings);
      expect(_nav('Days').hitTestable(), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(shell.currentState!.current, AppPage.days);
      expect(_nav('Days').hitTestable(), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(shell.currentState!.current, AppPage.today);
    },
  );

  testWidgets('an overlay hides the nav until the page changes', (
    tester,
  ) async {
    final shell = await _pump(tester);
    await tester.tap(find.text('overlay today'));
    await tester.pumpAndSettle();
    expect(_nav('Days').hitTestable(), findsNothing);
    shell.currentState!.go(AppPage.days);
    await tester.pumpAndSettle();
    expect(_nav('Today').hitTestable(), findsOneWidget);
  });
}
