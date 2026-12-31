// Seam: the alarm planner (lib/alarms/alarm_planner.dart) with the app's real services, fakes for
// the Worker and the phone's alarm code. Proves the phone gets the day's nudge list once the day
// is known, that a wake time changed with no signal moves the morning nudge, that a log saved with no signal moves it at once, that an unchanged plan isn't sent
// again, and that signing out clears the alarms. The list's rules are lib/core/nudges.dart,
// checked against the TypeScript by test/core_cases_test.dart.

import 'dart:convert';

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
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

  List<String> ids(String? list) => [
    for (final n in (jsonDecode(list!) as Map)['nudges'] as List)
      (n as Map)['id'] as String,
  ];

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
      nudgeSink: (list) async => sent.add(list),
      widgetSink: (_) async {},
      routineSink: (_) async {},
      // No phone here: no nudge link to take.
      takeLink: () async => null,
      listenLinks: (_) {},
    );
    await services.start();
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('waits for the day, then hands over its nudge list', () async {
    await settle();
    expect(sent, isEmpty, reason: 'nothing known yet');

    await services.cache.load(settingsQuery(services.api));
    await services.cache.load(dayQuery(services.api, monday));
    await settle();
    expect(sent, hasLength(1));
    final list = jsonDecode(sent.single!) as Map;
    expect(list['type'], 'ankr.nudges');
    expect(list['logs'], [at('2026-12-14T09:40'), at('2026-12-14T12:10')]);
    expect(ids(sent.single), contains('$monday:window:e1'));

    // The same answer again changes nothing.
    await services.cache.load(dayQuery(services.api, monday));
    await settle();
    expect(sent, hasLength(1));
  });

  test('a log saved with no signal moves the alarms at once', () async {
    await services.cache.load(settingsQuery(services.api));
    await services.cache.load(dayQuery(services.api, monday));
    await settle();
    server.offline = true;
    final id = await services.outbox.saveLog(
      startedAt: at('2026-12-14T14:20'),
      tz: zone,
    );
    await settle();
    expect(sent, hasLength(2));
    expect(ids(sent.last), contains('$monday:window:$id'));
    expect(ids(sent.last), isNot(contains('$monday:window:e1')));
    services.outbox.dispose();
  });

  test('a later wake time moves the morning nudge at once', () async {
    await services.cache.load(settingsQuery(services.api));
    await services.cache.load(dayQuery(services.api, monday));
    await settle();
    int morning() =>
        ((jsonDecode(sent.last!) as Map)['tomorrowMorning'] as Map)['at']
            as int;
    expect(morning(), at('2026-12-15T09:30'));
    server.offline = true;
    await services.outbox.saveRoutines(
      defaultRoutines.copyWith(
        wake: defaultRoutines.wake.copyWith(
          on: true,
          dayTimes: {'2026-12-15': 10 * 60},
        ),
      ),
    );
    await settle();
    expect(morning(), at('2026-12-15T10:30'));
    services.outbox.dispose();
  });

  test(
    'Pause all alerts stops the nudges at once, and off brings them back',
    () async {
      await services.cache.load(settingsQuery(services.api));
      await services.cache.load(dayQuery(services.api, monday));
      await settle();
      server.offline = true;
      await services.outbox.saveRoutines(
        defaultRoutines.copyWith(paused: true),
      );
      await settle();
      expect(ids(sent.last), isEmpty);
      await services.outbox.saveRoutines(defaultRoutines);
      await settle();
      expect(ids(sent.last), contains('$monday:window:e1'));
      services.outbox.dispose();
    },
  );

  test('signing out clears the alarms', () async {
    await services.cache.load(settingsQuery(services.api));
    await services.cache.load(dayQuery(services.api, monday));
    await settle();
    await services.signOut();
    await settle();
    expect(sent.last, isNull);
  });
}
