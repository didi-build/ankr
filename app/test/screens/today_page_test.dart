// Seam: the Today page wired to data (widget: the whole app, signed in, with fakes for the Worker
// and a clock the test moves). Proves Today draws the phone's kept day before any answer, follows
// the server's answer, moves its countdown each minute, closes the day at once on Going to bed
// (sending it through the outbox), says so when the server can't be reached, and leads to Add
// and My rhythm. How each row looks is the timeline's business; the words come from
// lib/view/today.dart, unit-tested in test/view/today_test.dart.

import 'dart:convert';

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/types.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/main.dart';
import 'package:ankr/ui/press.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

const zone = 'America/Toronto';
const monday = '2026-12-14';

/// A Toronto local time in December (UTC-5), "2026-12-14T12:10".
int at(String local) =>
    DateTime.parse('${local}Z').millisecondsSinceEpoch + 5 * hourMs;

class MovingClock implements Clock {
  MovingClock(this.at);

  int at;

  @override
  int now() => at;
}

/// The Worker's answer for Monday: breakfast at 9:40 and lunch at 12:10 (and a close, if given).
Map<String, Object?> mondayAnswer({String? closedAt}) {
  Map<String, Object?> entry(String id, String time, String name, int? gap) => {
    'id': id,
    'startedAt': at(time),
    'tz': zone,
    'day': monday,
    'note': id == 'e0' ? 'After the gym.' : null,
    'createdAt': at(time),
    'name': name,
    'gapMs': gap,
    'duringTheNight': false,
    'photos': <Object>[],
  };
  return {
    'day': monday,
    'closed': closedAt == null
        ? null
        : {'closedAt': at(closedAt), 'closedBy': 'bed'},
    'entries': [
      entry('e0', '2026-12-14T09:40', 'Breakfast', null),
      entry('e1', '2026-12-14T12:10', 'Lunch', 150 * minuteMs),
    ],
  };
}

void main() {
  initTimeZones();

  late FakeServer server;
  late MovingClock clock;
  late MemoryAnswerStore answers;

  setUp(() {
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': <String, Object>{},
      }
      ..routes['/api/days/$monday'] = mondayAnswer()
      ..routes['/api/days/$monday/close'] = {'closed': true};
    clock = MovingClock(at('2026-12-14T14:22'));
    answers = MemoryAnswerStore();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Reduced motion: the pulsing ring and breathing placeholders hold still, so frames settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: answers,
      zone: zone,
      clock: clock,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
  }

  testWidgets('shows the day from the server: the next step and the timeline', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('MONDAY, DEC 14'), findsOneWidget);
    expect(find.text('Next: snack'), findsOneWidget);
    expect(find.text('48 min'), findsOneWidget);
    expect(find.text(' · next nudge at 3:10'), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('After the gym.'), findsOneWidget);
    expect(find.text('2h 30m'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('2h 12m so far'), findsOneWidget);
    expect(find.text('Afternoon snack'), findsOneWidget);
    expect(find.text('around 3:10 to 4:10'), findsOneWidget);
  });

  testWidgets('draws the day kept on the phone before the server answers', (
    tester,
  ) async {
    answers.answers['day:$monday'] = (
      json: jsonEncode(mondayAnswer()),
      fetchedAt: clock.at,
    );
    server.offline = true;
    await open(tester);
    expect(find.text('Next: snack'), findsOneWidget);
    expect(find.text('Can’t reach Ankr'), findsNothing);
  });

  testWidgets('moves the countdown every minute', (tester) async {
    await open(tester);
    expect(find.text('48 min'), findsOneWidget);
    clock.at += minuteMs;
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('47 min'), findsOneWidget);
    expect(find.text('2h 13m so far'), findsOneWidget);
  });

  testWidgets('Going to bed closes the day at once and sends it', (
    tester,
  ) async {
    clock.at = at('2026-12-14T21:30');
    await open(tester);
    expect(find.text('Winding down'), findsOneWidget);

    server.offline = true;
    await tester.tap(find.text('Going to bed'));
    await tester.pumpAndSettle();
    expect(find.text('Day closed'), findsOneWidget);
    expect(find.text('9:30'), findsOneWidget);
    expect(find.text('Bed'), findsOneWidget);

    // Signal returns: the close is sent, and the day the server answers next has it too.
    server
      ..offline = false
      ..routes['/api/days/$monday'] = mondayAnswer(
        closedAt: '2026-12-14T21:30',
      );
    clock.at += 5000;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(
      server.requests.where((r) => r.url.path == '/api/days/$monday/close'),
      isNotEmpty,
    );
    expect(find.text('Day closed'), findsOneWidget);
    expect(find.text('Winding down'), findsNothing);
  });

  testWidgets('says so when the server can’t be reached and nothing is kept', (
    tester,
  ) async {
    server.offline = true;
    await open(tester);
    expect(find.text('Can’t reach Ankr'), findsOneWidget);
    expect(find.text('MONDAY, DEC 14'), findsOneWidget);
  });

  testWidgets('Log food opens Add; the sliders open My rhythm', (tester) async {
    clock.at = at('2026-12-14T15:15');
    await open(tester);
    expect(find.text('Snack time'), findsOneWidget);
    await tester.tap(find.text('Log food').first);
    await tester.pumpAndSettle();
    expect(find.text('ADD'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Snack time'), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Press && w.label == 'My rhythm settings',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('SETTINGS'), findsOneWidget);
  });
}
