// Seam: the mornings the phone's wake alarm kept (WakeAlarms.java, through AlarmsChannel.kt's
// takeRuns and doneRuns) with the app's real services and a fake Worker. Proves they are sent as
// runs when the app opens signed in and when it comes back, that the phone is told which ones the
// app took, and that nothing is taken while signed out.

import 'dart:convert';

import 'package:ankr/alarms/phone_runs.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/core/local_time.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show MovingClock, at, zone;
import '../support/fakes.dart';

class FakePhoneRuns implements PhoneRuns {
  final kept = <Map<String, Object?>>[];
  final taken = <List<Object?>>[];

  @override
  Future<String?> take() async => jsonEncode(kept);

  @override
  Future<void> done(String taken) async {
    final list = jsonDecode(taken) as List;
    this.taken.add(list);
    kept.removeWhere(
      (k) => list.any(
        (t) => (t as Map)['id'] == k['id'] && t['updatedAt'] == k['updatedAt'],
      ),
    );
  }
}

Map<String, Object?> wakeRun(String id, {int updatedAt = 1, int snoozes = 0}) =>
    {
      'id': id,
      'day': '2026-12-14',
      'updatedAt': updatedAt,
      'body': {
        'kind': 'wake',
        'rangAt': 1000,
        'snoozes': snoozes,
        'upAt': null,
        'stillUpAt': null,
        'rangAgain': false,
      },
    };

void main() {
  initTimeZones();

  late FakeServer server;
  late FakePhoneRuns phone;
  late MemoryTokenStore tokens;

  AppServices services() => AppServices(
    client: server.client,
    baseUrl: Uri.parse('https://ankr.test'),
    credentials: FakeCredentials(),
    tokens: tokens,
    answers: MemoryAnswerStore(),
    zone: zone,
    clock: MovingClock(at('2026-12-14T08:00')),
    nudgeSink: (_) async {},
    widgetSink: (_) async {},
    routineSink: (_) async {},
    takeLink: () async => null,
    listenLinks: (_) {},
    phoneRuns: phone,
  );

  List<String> runPuts() => [
    for (final r in server.requests)
      if (r.method == 'PUT' && r.url.path.startsWith('/api/runs/'))
        '${r.url.pathSegments.last} snoozes ${(jsonDecode(r.body) as Map)['body']['snoozes']}',
  ];

  setUp(() {
    server = FakeServer()
      ..routes['PUT /api/runs/r1'] = {'id': 'r1', 'stored': true}
      ..routes['PUT /api/runs/r2'] = {'id': 'r2', 'stored': true};
    phone = FakePhoneRuns();
    tokens = MemoryTokenStore()..token = 'kept';
  });

  Future<void> settle(AppServices s) async {
    await Future<void>.delayed(Duration.zero);
    await s.outbox.whenIdle();
  }

  test(
    'opening signed in sends the kept mornings and tells the phone',
    () async {
      phone.kept.addAll([wakeRun('r1'), wakeRun('r2', snoozes: 2)]);
      final s = services();
      await s.start();
      await settle(s);
      expect(runPuts(), ['r1 snoozes 0', 'r2 snoozes 2']);
      expect(phone.taken.single, [
        {'id': 'r1', 'updatedAt': 1},
        {'id': 'r2', 'updatedAt': 1},
      ]);
      expect(phone.kept, isEmpty);
    },
  );

  test('coming back sends a morning that changed while away', () async {
    final s = services();
    await s.start();
    await settle(s);
    expect(runPuts(), isEmpty);
    phone.kept.add(wakeRun('r1', updatedAt: 5, snoozes: 1));
    s.resumed();
    await settle(s);
    expect(runPuts(), ['r1 snoozes 1']);
  });

  test('signed out, the phone keeps its mornings', () async {
    final s = services();
    await s.start();
    await settle(s);
    await s.signOut();
    phone.kept.add(wakeRun('r1'));
    s.resumed();
    await settle(s);
    expect(runPuts(), isEmpty);
    expect(phone.kept, hasLength(1));
  });
}
