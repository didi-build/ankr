// Seam: the widget planner (lib/home_widget/widget_planner.dart) with the app's real services,
// fakes for the Worker and the phone's widget. Proves the widget gets today's plan once the day is
// known, that a log saved with no signal moves it at once, that an unchanged plan isn't sent again,
// and that signing out clears it. The plan's words are lib/view/home_widget.dart's, tested in
// test/view/home_widget_test.dart.

import 'dart:convert';

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/queries.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart'
    show MovingClock, at, monday, mondayAnswer, zone;
import '../support/fakes.dart';

void main() {
  initTimeZones();

  late FakeServer server;
  late AppServices services;
  late List<String?> sent;

  List<Object?> logs(String? plan) =>
      (jsonDecode(plan!) as Map)['logs'] as List<Object?>;

  setUp(() async {
    sent = [];
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': <String, Object>{},
      }
      ..routes['/api/days/$monday'] = mondayAnswer();
    services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(at('2026-12-14T14:22')),
      nudgeSink: (_) async {},
      widgetSink: (plan) async => sent.add(plan),
      takeLink: () async => null,
      listenLinks: (_) {},
    );
    await services.start();
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  Future<void> loadDay() async {
    await services.cache.load(settingsQuery(services.api));
    await services.cache.load(dayQuery(services.api, monday));
    await settle();
  }

  test('waits for the day, then hands over its plan', () async {
    await settle();
    expect(sent, isEmpty, reason: 'nothing known yet');

    await loadDay();
    expect(sent, hasLength(1));
    final plan = jsonDecode(sent.single!) as Map;
    expect(plan['type'], 'ankr.widget');
    expect(logs(sent.single), [at('2026-12-14T09:40'), at('2026-12-14T12:10')]);
    expect(((plan['phases'] as List).first as Map)['sub'], 'since lunch');

    // The same answer again changes nothing.
    await services.cache.load(dayQuery(services.api, monday));
    await settle();
    expect(sent, hasLength(1));
  });

  test('a log saved with no signal moves the widget at once', () async {
    await loadDay();
    server.offline = true;
    await services.outbox.saveLog(startedAt: at('2026-12-14T14:20'), tz: zone);
    await settle();
    expect(sent, hasLength(2));
    expect(logs(sent.last), hasLength(3));
    services.outbox.dispose();
  });

  test('signing out clears the widget', () async {
    await loadDay();
    await services.signOut();
    await settle();
    expect(sent.last, isNull);
  });
}
