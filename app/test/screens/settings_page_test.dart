// Seam: My rhythm and its Account sheet wired to data (widget: the whole app, signed in, with fakes
// for the Worker, the phone's Downloads and browser, and a fixed clock). Proves it opens from
// Today's sliders, shows the saved settings, saves a change at once, goes back (and says so) when a
// save fails, and returns to Today; and that the Account sheet exports, opens Privacy, closes on
// back or a drag, signs out, and deletes only after the staged hold. What each switch does is
// lib/view/rhythm.dart's business, unit-tested in test/view/rhythm_test.dart.

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/main.dart';
import 'package:ankr/screens/settings/settings_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import 'today_page_test.dart'
    show MovingClock, at, monday, mondayAnswer, pressLabelled, zone;

void main() {
  initTimeZones();

  late FakeServer server;
  late AppServices services;
  late List<(String, String, int)> saved;
  late List<Uri> opened;

  setUp(() {
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': {'nudgesOn': true, 'nudgeAfterMinutes': 180},
      }
      ..routes['/api/account'] = {
        'email': 'person@example.test',
        'name': 'Sam',
        'pictureUrl': null,
      }
      ..routes['/api/alerts'] = {'saved': true}
      ..routes['/api/account/export'] = [80, 75, 3, 4]
      ..headers['/api/account/export'] = {
        'content-disposition':
            'attachment; filename="ankr-export-2026-12-14.zip"',
      }
      ..routes['DELETE /api/account'] = {'deleted': true}
      ..routes['/api/days/$monday'] = mondayAnswer();
  });

  Finder toggle(String label) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.label == label &&
        w.properties.toggled != null,
  );

  bool isOn(WidgetTester tester, String label) =>
      tester.widget<Semantics>(toggle(label)).properties.toggled!;

  Future<void> openSettings(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    saved = [];
    opened = [];
    services = AppServices(
      saveDownload: (name, mime, bytes) async {
        saved.add((name, mime, bytes.length));
        return 'Downloads';
      },
      openUrl: (url) async {
        opened.add(url);
        return true;
      },
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(at('2026-12-14T14:22')),
      // No phone here: no nudge link to take.
      takeLink: () async => null,
      listenLinks: (_) {},
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the saved settings, the person and the day', (
    tester,
  ) async {
    await openSettings(tester);
    expect(find.text('My rhythm'), findsOneWidget);
    expect(find.text('3 h'), findsOneWidget);
    expect(find.text('S'), findsOneWidget, reason: 'Sam’s first letter');
    expect(isOn(tester, 'Nudges'), isTrue);
    await tester.scrollUntilVisible(find.text('New day starts at'), 200);
    expect(find.text('5:00 am'), findsOneWidget);
    expect(find.text('9 pm'), findsOneWidget);
  });

  testWidgets('a change shows at once and is saved', (tester) async {
    await openSettings(tester);
    await tester.tap(pressLabelled('More: Nudge me after'));
    await tester.pumpAndSettle();
    expect(find.text('4 h'), findsOneWidget);
    expect(
      server.bodyOf('/api/alerts'),
      containsPair('nudgeAfterMinutes', 240),
    );
    expect(
      server.bodyOf('/api/alerts'),
      containsPair('softReminderMinutes', 300),
    );

    await tester.tap(toggle('Nudges'));
    await tester.pumpAndSettle();
    expect(isOn(tester, 'Nudges'), isFalse);
    expect(isOn(tester, 'Notifications'), isFalse);
    expect(find.text('Nudge me after'), findsNothing);
    expect(server.bodyOf('/api/alerts'), containsPair('nudgesOn', false));
  });

  testWidgets('a failed save goes back and says so', (tester) async {
    server.routes['/api/alerts'] = (500, {'error': 'boom'});
    await openSettings(tester);
    await tester.tap(toggle('Nudges'));
    await tester.pumpAndSettle();
    expect(isOn(tester, 'Nudges'), isTrue);
    expect(find.text(couldNotSave), findsOneWidget);
  });

  testWidgets('back returns to Today', (tester) async {
    await openSettings(tester);
    await tester.tap(pressLabelled('Back to Today'));
    await tester.pumpAndSettle();
    expect(find.text('My rhythm'), findsNothing);
    expect(find.text('MONDAY, DEC 14'), findsOneWidget);
  });

  /// Sign-in is checked at a wider view: the test font draws every letter 1 em wide, so its
  /// Google button would not fit 400 px.
  void widen(WidgetTester tester) =>
      tester.view.physicalSize = const Size(800, 860);

  Future<void> openAccount(WidgetTester tester) async {
    await openSettings(tester);
    await tester.tap(pressLabelled('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsOneWidget);
  }

  testWidgets('Account exports to Downloads and opens Privacy', (tester) async {
    await openAccount(tester);
    expect(find.text('Sam'), findsOneWidget);
    await tester.tap(pressLabelled('Export my data'));
    await tester.pumpAndSettle();
    expect(saved, [('ankr-export-2026-12-14.zip', 'application/zip', 4)]);
    expect(
      find.text('Saved ankr-export-2026-12-14.zip to Downloads.'),
      findsOneWidget,
    );
    await tester.tap(pressLabelled('Privacy'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://ankr.test/privacy')]);
  });

  testWidgets('a failed export says so', (tester) async {
    server.routes['/api/account/export'] = (500, {'error': 'boom'});
    await openAccount(tester);
    await tester.tap(pressLabelled('Export my data'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(find.text(notExported), findsOneWidget);
  });

  testWidgets('back closes the sheet, then leaves My rhythm', (tester) async {
    await openAccount(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsNothing);
    expect(find.text('My rhythm'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('My rhythm'), findsNothing);
  });

  testWidgets('a drag down closes the sheet; a short one springs back', (
    tester,
  ) async {
    await openAccount(tester);
    await tester.timedDrag(
      find.text('Account'),
      const Offset(0, 60),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsOneWidget);
    await tester.timedDrag(
      find.text('Account'),
      const Offset(0, 200),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsNothing);
  });

  testWidgets('Sign out goes back to sign-in', (tester) async {
    await openAccount(tester);
    widen(tester);
    await tester.tap(pressLabelled('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(
      server.requests.map((r) => r.url.path),
      contains('/api/auth/sign-out'),
    );
  });

  Future<void> holdToDelete(WidgetTester tester) async {
    final button = find.text('Delete account').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Are you sure?').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Are you really sure?').first);
    await tester.pumpAndSettle();
    final hold = await tester.startGesture(
      tester.getCenter(find.text('Hold for 5 seconds to delete').first),
    );
    await tester.pump(); // The fill's first frame: its clock starts here.
    await tester.pump(const Duration(seconds: 2));
    expect(
      server.requests.where((r) => r.method == 'DELETE'),
      isEmpty,
      reason: 'not yet held long enough',
    );
    await tester.pump(const Duration(seconds: 3, milliseconds: 100));
    await hold.up();
    await tester.pumpAndSettle();
  }

  testWidgets('Delete account asks three times, then deletes after the hold', (
    tester,
  ) async {
    await openAccount(tester);
    widen(tester);
    final button = find.text('Delete account').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Keep my account'), findsOneWidget);
    await tester.tap(pressLabelled('Keep my account'));
    await tester.pumpAndSettle();
    expect(find.text('Delete account'), findsWidgets);

    await holdToDelete(tester);
    expect(
      server.requests.where((r) => r.method == 'DELETE').map((r) => r.url.path),
      ['/api/account'],
    );
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(services.outbox.items, isEmpty);
  });

  testWidgets('a failed delete stays signed in and says so', (tester) async {
    server.routes['DELETE /api/account'] = (500, {'error': 'boom'});
    await openAccount(tester);
    await holdToDelete(tester);
    expect(find.text(notDeleted), findsOneWidget);
    expect(find.text('Hold for 5 seconds to delete'), findsWidgets);
  });
}
