// Seam: My rhythm wired to data (widget: the whole app, signed in, with fakes for the Worker and a
// fixed clock). Proves it opens from Today's sliders, shows the saved settings, saves a change at
// once, goes back (and says so) when a save fails, and returns to Today. What each switch does is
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
    final services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(at('2026-12-14T14:22')),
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
}
