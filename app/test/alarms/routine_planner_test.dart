// Seam: the routine planner (lib/alarms/routine_planner.dart) with the app's real services, a
// fake Worker and a fake phone alarm sink. Proves it asks the server for the routines, hands the
// phone a plan once they are known, takes routines saved with no signal at once, and clears the
// plan at sign-out. The plan's contents are test/alarms/routine_plan_test.dart.

import 'dart:convert';

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show MovingClock, at, zone;
import '../support/fakes.dart';

void main() {
  initTimeZones();

  late FakeServer server;
  late AppServices services;
  late List<String?> sent;

  final everyDayWake = defaultRoutines.copyWith(
    wake: defaultRoutines.wake.copyWith(on: true),
  );

  List<String> kinds(String? plan) => [
    for (final a in (jsonDecode(plan!) as Map)['alarms'] as List)
      '${(a as Map)['day']} ${a['kind']}',
  ];

  setUp(() async {
    sent = [];
    server = FakeServer()..routes['/api/routines'] = everyDayWake.toJson();
    services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(at('2026-12-14T06:00')),
      nudgeSink: (_) async {},
      widgetSink: (_) async {},
      routineSink: (plan) async => sent.add(plan),
      takeLink: () async => null,
      listenLinks: (_) {},
    );
    await services.start();
  });

  Future<void> settle() async {
    await services.cache.whenIdle();
    await Future<void>.delayed(Duration.zero);
  }

  test('asks for the routines, then hands over the week of alarms', () async {
    await settle();
    expect(
      server.requests.where((r) => r.url.path == '/api/routines'),
      hasLength(1),
    );
    expect(sent, hasLength(1));
    expect(kinds(sent.single).first, '2026-12-14 wake');
    expect(kinds(sent.single), hasLength(7));
  });

  test('routines saved with no signal change the plan at once', () async {
    await settle();
    server.offline = true;
    await services.outbox.saveRoutines(
      everyDayWake.copyWith(wake: everyDayWake.wake.copyWith(on: false)),
    );
    await settle();
    expect(sent, hasLength(2));
    expect(kinds(sent.last), isEmpty);
    expect(services.outbox.waiting, 1, reason: 'sent when signal returns');
  });

  test('signing out clears the plan', () async {
    await settle();
    await services.signOut();
    await settle();
    expect(sent.last, isNull);
  });

  test('a failed ask is not repeated on every change', () async {
    server.routes['/api/routines'] = (503, {'error': 'down'});
    services.cache.invalidateAll();
    await settle();
    for (var i = 0; i < 5; i++) {
      services.cache.invalidateAll();
      await settle();
    }
    expect(
      server.requests.where((r) => r.url.path == '/api/routines').length,
      lessThanOrEqualTo(2),
    );
  });
}
