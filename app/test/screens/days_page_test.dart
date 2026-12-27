// Seam: Looking back wired to data (widget: the whole app, signed in, with fakes for the Worker
// and a fixed clock). Proves Days switches between
// Week and Trends, shows the week from the server's answer, and counts a log saved on this
// phone before the server has it. The numbers come from lib/view/days.dart, unit-tested in
// test/view/days_test.dart. The gym (ADR 0031): a run shows as a tile on Week, opens its tasks,
// and Trends' suggested ~time goes into the routines on the phone.

import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/main.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/ui/day_detail.dart';
import 'package:ankr/ui/week_dots.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;

import '../support/fakes.dart';
import 'today_page_test.dart'
    show MovingClock, at, monday, mondayAnswer, pressLabelled, zone;

void main() {
  initTimeZones();

  late FakeServer server;
  late AppServices services;

  setUp(() {
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': <String, Object>{},
      }
      ..routes['/api/days/$monday'] = mondayAnswer()
      ..routes['/api/days'] = {
        'days': [mondayAnswer()],
      };
  });

  Future<void> openDays(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    services = AppServices(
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
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Days',
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the gym: a tile on Week with its tasks, and a ~time to change on Trends',
    (tester) async {
      server
        ..routes['/api/routines'] = defaultRoutines
            .copyWith(
              commitments: [
                defaultRoutines.commitments.single.copyWith(days: everyDay),
              ],
            )
            .toJson()
        ..routes['/api/runs'] = {
          'runs': [
            {
              'id': 'r1',
              'day': monday,
              'updatedAt': 1,
              'body': {
                'kind': 'commitment',
                'commitmentId': 'gym',
                'rangAt': at('2026-12-14T08:00'),
                'snoozedMinutes': 0,
                'startedAt': at('2026-12-14T08:01'),
                'arrivedAt': at('2026-12-14T08:33'),
                'skipped': false,
                'tasks': [
                  {
                    'taskId': 'bag',
                    'name': 'Pack my gym bag',
                    'plannedMinutes': 5,
                    'status': 'done',
                    'startedAt': at('2026-12-14T08:01'),
                    'at': at('2026-12-14T08:09'),
                  },
                ],
              },
            },
          ],
        };
      await openDays(tester);
      expect(find.text('Gym at 8:33 · 1 of 5 tasks'), findsOneWidget);
      await tester.tap(find.text('1/5'));
      await tester.pumpAndSettle();
      expect(find.text('At the gym 8:33'), findsOneWidget);
      expect(find.text('8:09'), findsOneWidget);

      await tester.tap(find.text('Trends'));
      await tester.pumpAndSettle();
      expect(find.text('On time 0 of 1'), findsOneWidget);
      expect(
        find.text('Pack my gym bag usually takes 8 min, not ~5.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Change to ~8 min'));
      await tester.pumpAndSettle();
      final saved = services.outbox.latestRoutines!;
      expect(
        saved.commitments.single.tasks.firstWhere((t) => t.id == 'bag').minutes,
        8,
      );
      expect(find.text('Change to ~8 min'), findsNothing);
    },
  );

  testWidgets('Trends shows the week and its numbers', (tester) async {
    await openDays(tester);
    expect(find.text('Looking back'), findsOneWidget);
    expect(
      server.requests.map((r) => r.url.toString()),
      contains('https://ankr.test/api/days?from=2026-11-17&to=$monday'),
    );

    await tester.tap(find.text('Trends'));
    await tester.pumpAndSettle();
    expect(find.byType(WeekDots), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('2h 30m'), findsOneWidget);
    expect(
      find.text('Your rhythm is 3 to 4 h.', findRichText: true),
      findsNothing,
    );
    expect(
      find.text('On average this week. Your rhythm is 3 to 4 h.'),
      findsOneWidget,
    );
    expect(find.text('9:40'), findsOneWidget);
    expect(find.text('am, on average.'), findsOneWidget);
    // Today is still going: no last log and no logs a day yet.
    expect(find.text('–'), findsWidgets);

    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.byType(WeekDots), findsNothing);
  });

  testWidgets('a log saved on this phone counts before the server has it', (
    tester,
  ) async {
    await openDays(tester);
    await tester.tap(find.text('Trends'));
    await tester.pumpAndSettle();
    server.offline = true;
    await services.outbox.saveLog(startedAt: at('2026-12-14T14:00'), tz: zone);
    await tester.pumpAndSettle();
    // Gaps now 2h 30m and 1h 50m: 2h 10m on average.
    expect(find.text('2h 10m'), findsOneWidget);

    // Signal returns and the outbox sends it.
    final entryId = services.outbox.items.whereType<EntryItem>().single.entryId;
    server
      ..offline = false
      ..routes['/api/entries/$entryId'] = {'ok': true};
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(services.outbox.items, isEmpty);
  });

  testWidgets('Week shows a strip per day; a log opens inside its card and a '
      'second tap closes it', (tester) async {
    await openDays(tester);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('9:40 am · so far'), findsOneWidget);
    expect(find.text('Gap: 2h 30m'), findsOneWidget);
    expect(find.byType(LogDetail), findsNothing);

    await tester.tap(pressLabelled('Lunch at 12:10'));
    await tester.pumpAndSettle();
    // All of its photos at once.
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('+1 min'), findsOneWidget);
    expect(find.text('+2 min'), findsOneWidget);
    // In the page, not over it: the nav stays.
    expect(pressLabelled('Lunch at 12:10').hitTestable(), findsOneWidget);

    // Another log's tile moves to it.
    await tester.tap(pressLabelled('Breakfast at 9:40'));
    await tester.pumpAndSettle();
    expect(find.text('After the gym.').hitTestable(), findsOneWidget);

    await tester.tap(pressLabelled('Breakfast at 9:40'));
    await tester.pumpAndSettle();
    expect(find.byType(LogDetail), findsNothing);
  });

  testWidgets('a sideways swipe goes to the next item of the day, gym or food, '
      'and stays on Looking back', (tester) async {
    server
      ..routes['/api/routines'] = defaultRoutines.toJson()
      ..routes['/api/runs'] = {
        'runs': [
          {
            'id': 'r1',
            'day': monday,
            'updatedAt': 1,
            'body': {
              'kind': 'commitment',
              'commitmentId': 'gym',
              'rangAt': at('2026-12-14T08:00'),
              'startedAt': at('2026-12-14T08:01'),
              'arrivedAt': at('2026-12-14T08:33'),
              'skipped': false,
              'tasks': <Object>[],
            },
          },
        ],
      };
    await openDays(tester);
    await tester.tap(find.text('0/5'));
    await tester.pumpAndSettle();
    expect(find.text('At the gym 8:33').hitTestable(), findsOneWidget);
    final gymHeight = tester.getSize(find.byType(PageView)).height;

    Future<void> swipe(double dx) async {
      await tester.fling(find.byType(PageView), Offset(dx, 0), 1000);
      await tester.pumpAndSettle();
    }

    await swipe(-300);
    expect(find.text('After the gym.').hitTestable(), findsOneWidget);
    // The card grew to fit the photo.
    expect(
      tester.getSize(find.byType(PageView)).height,
      greaterThan(gymHeight + 50),
    );
    await swipe(-300);
    expect(pressLabelled('Edit Lunch').hitTestable(), findsOneWidget);
    // Nothing after the last one, and the page stays put.
    await swipe(-300);
    expect(pressLabelled('Edit Lunch').hitTestable(), findsOneWidget);
    await swipe(300);
    await swipe(300);
    expect(find.text('At the gym 8:33').hitTestable(), findsOneWidget);
    await swipe(300);
    expect(find.text('Looking back').hitTestable(), findsOneWidget);
  });

  testWidgets('a past gym and a past log can be deleted, and a note changed, '
      'from the day card (ADR 0040)', (tester) async {
    const friday = '2026-12-11';
    server
      ..routes['/api/days'] = {
        'days': [
          {
            'day': friday,
            'closed': null,
            'entries': [
              {
                'id': 'f1',
                'startedAt': at('2026-12-11T12:10'),
                'tz': zone,
                'day': friday,
                'note': 'Soup',
                'createdAt': at('2026-12-11T12:10'),
                'name': 'Lunch',
                'gapMs': null,
                'duringTheNight': false,
                'photos': <Object>[],
              },
            ],
          },
          mondayAnswer(),
        ],
      }
      ..routes['/api/routines'] = defaultRoutines.toJson()
      ..routes['/api/runs'] = {
        'runs': [
          {
            'id': 'r1',
            'day': friday,
            'updatedAt': 1,
            'body': {
              'kind': 'commitment',
              'commitmentId': 'gym',
              'rangAt': at('2026-12-11T08:00'),
              'startedAt': at('2026-12-11T08:01'),
              'arrivedAt': at('2026-12-11T08:33'),
              'skipped': false,
              'tasks': <Object>[],
            },
          },
        ],
      }
      ..routes['/api/runs/r1'] = {'stored': true}
      ..routes['/api/entries/f1/note'] = {'ok': true}
      ..routes['DELETE /api/entries/f1'] = {'ok': true};
    await openDays(tester);
    Future<void> tap(Finder what) async {
      await tester.ensureVisible(what);
      await tester.pumpAndSettle();
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    await tap(find.text('0/5'));
    // In view once opened. Scrolling to it would also swipe the day's pages sideways.
    await tester.tap(pressLabelled('Edit Gym'));
    await tester.pumpAndSettle();
    expect(find.text('Friday · at the gym 8:33'), findsOneWidget);
    await tap(find.text('Delete gym'));
    await tap(find.text('Tap again to delete'));
    expect(find.text('Gym deleted'), findsOneWidget);
    expect(find.text('0/5'), findsNothing);
    await tap(find.text('Undo'));
    // Back, and closed.
    expect(find.text('0/5'), findsOneWidget);
    expect(find.byType(CommitmentDetail), findsNothing);

    final lunch = pressLabelled('Lunch at 12:10');
    await tap(lunch.last);
    await tap(pressLabelled('Edit Lunch'));
    expect(find.text('Friday · 12:10'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Soup and toast');
    await tap(find.text('Save'));
    expect(find.text('Soup and toast').hitTestable(), findsOneWidget);

    await tap(pressLabelled('Edit Lunch'));
    await tap(find.text('Delete lunch'));
    await tap(find.text('Tap again to delete'));
    expect(find.text('Lunch deleted'), findsOneWidget);
    expect(lunch, findsOneWidget, reason: 'today’s own lunch stays');
    // Leaving the app doesn't wait for Undo.
    services.paused();
    await tester.pumpAndSettle();
    expect(
      server.requests.where((r) => r.method != 'GET').map((r) => r.url.path),
      containsAllInOrder(['/api/entries/f1/note', '/api/entries/f1']),
    );
    expect(services.outbox.items, isEmpty);
  });
}
