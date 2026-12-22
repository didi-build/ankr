// Seam: the Today page wired to data (widget: the whole app, signed in, with fakes for the Worker
// and a clock the test moves). Proves Today draws the phone's kept day before any answer, follows
// the server's answer, moves its countdown each minute, closes the day at once on Going to bed
// (sending it through the outbox), says so when the server can't be reached, and leads to Add
// and My rhythm. How each row looks is the timeline's business; the words come from
// lib/view/today.dart, unit-tested in test/view/today_test.dart.

import 'dart:async';
import 'dart:convert';

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/core/types.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/main.dart';
import 'package:ankr/update/apk_downloads.dart';
import 'package:ankr/update/phone_updates.dart';
import 'package:ankr/ui/timeline.dart';
import 'package:ankr/ui/press.dart';
import 'package:ankr/ui/pull_refresh.dart';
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
    'photos': [
      for (var k = 0; k < (id == 'e1' ? 3 : 1); k++)
        {
          'id': '$id-p$k',
          'entryId': id,
          'takenAt': at(time) + k * minuteMs,
          'position': k,
          'width': 1600,
          'height': 1200,
          'uploadedAt': k == 0 ? at(time) : null,
          'url': k == 0 ? '/api/photos/$id-p$k' : null,
        },
    ],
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

/// A 1×1 PNG, standing in for a meal photo.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Finder pressLabelled(String label) =>
    find.byWidgetPredicate((w) => w is Press && w.label == label);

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
      ..routes['/api/days/$monday/close'] = {'closed': true}
      ..routes['/api/photos/e0-p0'] = png
      ..routes['/api/photos/e1-p0'] = png;
    clock = MovingClock(at('2026-12-14T14:22'));
    answers = MemoryAnswerStore();
  });

  Future<AppServices> open(
    WidgetTester tester, {
    OutboxStore? outbox,
    PhoneUpdates updates = const NoPhoneUpdates(),
    FetchApk? fetchApk,
  }) async {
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
      outboxStore: outbox,
      zone: zone,
      clock: clock,
      // No phone here: no nudge link to take.
      takeLink: () async => null,
      listenLinks: (_) {},
      phoneUpdates: updates,
      fetchApk: fetchApk,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
    return services;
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

  testWidgets('a newer build shows as a toast: download, then install', (
    tester,
  ) async {
    server.routes[releasesPath] = [release(140, bytes: 62718842)];
    final phone = FakePhoneUpdates(build: 139);
    final apk = Completer<String>();
    await open(
      tester,
      updates: phone,
      fetchApk: (_, onProgress) {
        onProgress(0.42);
        return apk.future;
      },
    );
    expect(find.text('New update'), findsOneWidget);
    expect(find.text('Next: snack'), findsOneWidget);
    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(find.text('Downloading 42%'), findsOneWidget);
    apk.complete('/updates/ankr-140.apk');
    await tester.pumpAndSettle();
    expect(phone.opened, ['/updates/ankr-140.apk']);
    expect(find.text('Install'), findsOneWidget);
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    expect(phone.opened, hasLength(2));
    await tester.fling(find.text('Update ready'), const Offset(0, -40), 600);
    await tester.pumpAndSettle();
    expect(find.text('Update ready'), findsNothing);
  });

  testWidgets('moves the countdown every minute', (tester) async {
    await open(tester);
    expect(find.text('48 min'), findsOneWidget);
    clock.at += minuteMs;
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('47 min'), findsOneWidget);
    expect(find.text('2h 13m so far'), findsOneWidget);
  });

  testWidgets(
    'the morning: a run saved on this phone shows at once, and its countdown opens the checklist',
    (tester) async {
      server
        ..routes['/api/routines'] = defaultRoutines
            .copyWith(
              commitments: [
                defaultRoutines.commitments.single.copyWith(days: everyDay),
              ],
            )
            .toJson()
        ..routes['/api/days/$monday'] = {
          'day': monday,
          'closed': null,
          'entries': <Object>[],
        };
      clock.at = at('2026-12-14T08:08');
      final services = await open(tester);
      expect(find.text('Get ready for gym'), findsOneWidget);
      expect(find.text('~25 min'), findsOneWidget);
      expect(find.text('8:30 to 9:30 · commitment'), findsOneWidget);

      // The phone's alarm code hands over the started checklist (no signal needed).
      server.offline = true;
      await services.outbox.saveRun(
        runId: 'r1',
        day: monday,
        updatedAt: at('2026-12-14T08:07'),
        body: {
          'kind': 'commitment',
          'commitmentId': 'gym',
          'rangAt': at('2026-12-14T08:00'),
          'snoozedMinutes': 0,
          'startedAt': at('2026-12-14T08:01'),
          'arrivedAt': null,
          'skipped': false,
          'tasks': [
            {
              'taskId': 'teeth',
              'name': 'Brush my teeth',
              'plannedMinutes': 3,
              'status': 'done',
              'startedAt': null,
              'at': at('2026-12-14T08:03'),
            },
          ],
        },
      );
      await tester.pump();
      expect(find.text('22 min until gym'), findsOneWidget);
      expect(find.text('1 of 5 ready · 0 min ahead'), findsOneWidget);
      expect(find.text('1 of 5'), findsOneWidget);

      await tester.tap(find.text('22 min until gym'));
      expect(services.readyRun.value, 'r1');

      // Signal back: the run is sent.
      server
        ..offline = false
        ..routes['PUT /api/runs/r1'] = {'id': 'r1', 'stored': true};
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(services.outbox.items, isEmpty);
    },
  );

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

  testWidgets(
    'with nothing kept but a log saved here, offline shows that log',
    (tester) async {
      final waiting = MemoryOutboxStore();
      await waiting.addAll([
        EntryItem(
          entryId: 'n1',
          startedAt: at('2026-12-14T12:40'),
          tz: zone,
          note: 'Soup',
          createdAt: at('2026-12-14T12:40'),
        ),
      ]);
      server.offline = true;
      await open(tester, outbox: waiting);
      expect(find.text('Can’t reach Ankr'), findsNothing);
      expect(find.text('Soup'), findsOneWidget);
      expect(find.text('On phone'), findsOneWidget);

      // Signal returns: the log is sent and no longer marked.
      server
        ..offline = false
        ..routes['/api/entries/n1'] = {'saved': true};
      clock.at += 5000;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('On phone'), findsNothing);
    },
  );

  testWidgets('pulling the timeline down asks the server again', (
    tester,
  ) async {
    await open(tester);
    int dayAsks() =>
        server.requests.where((r) => r.url.path == '/api/days/$monday').length;
    final before = dayAsks();
    await tester.drag(find.byType(Timeline), const Offset(0, 400));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    // The refresh shows for at least its minimum time, even with animations off.
    await tester.pump(const Duration(milliseconds: refreshMinMs));
    await tester.pumpAndSettle();
    expect(dayAsks(), before + 1);
  });

  testWidgets('Log food opens Add; the sliders open My rhythm', (tester) async {
    clock.at = at('2026-12-14T15:15');
    await open(tester);
    expect(find.text('Snack time'), findsOneWidget);
    await tester.tap(find.text('Log food').first);
    await tester.pumpAndSettle();
    expect(find.text('What are you having?'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Snack time'), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Press && w.label == 'My rhythm settings',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My rhythm'), findsOneWidget);
  });

  testWidgets('a card opens its entry full screen; steps, back and Close', (
    tester,
  ) async {
    await open(tester);
    expect(
      server.requests.map((r) => r.url.path),
      containsAll(['/api/photos/e0-p0', '/api/photos/e1-p0']),
      reason: 'the day\'s photos are fetched with the day',
    );

    await tester.tap(pressLabelled('Open Lunch, 12:10'));
    await tester.pumpAndSettle();
    expect(find.text('12:10 · MONDAY, DEC 14'), findsOneWidget);
    expect(find.text('3 photos'), findsOneWidget);
    expect(find.text('2h 30m after breakfast'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(pressLabelled('Latest'), findsOneWidget);

    await tester.tap(find.text('1 / 3'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.tap(pressLabelled('Breakfast'));
    await tester.pumpAndSettle();
    expect(find.text('9:40 · MONDAY, DEC 14'), findsOneWidget);
    expect(pressLabelled('Start'), findsOneWidget);

    // Android's back closes the pager, not the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('9:40 · MONDAY, DEC 14'), findsNothing);
    expect(find.text('Next: snack'), findsOneWidget);

    await tester.tap(pressLabelled('Open Breakfast, 9:40'));
    await tester.pumpAndSettle();
    await tester.tap(pressLabelled('Close'));
    await tester.pumpAndSettle();
    expect(find.text('9:40 · MONDAY, DEC 14'), findsNothing);
  });

  testWidgets('a drag down closes the pager; a short one springs back', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(pressLabelled('Open Lunch, 12:10'));
    await tester.pumpAndSettle();

    await tester.timedDrag(
      find.text('Lunch').last,
      const Offset(0, 60),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('12:10 · MONDAY, DEC 14'), findsOneWidget);

    await tester.timedDrag(
      find.text('Lunch').last,
      const Offset(0, 240),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('12:10 · MONDAY, DEC 14'), findsNothing);
  });
}
