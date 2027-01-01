// Seam: "Be somewhere on time" (ADR 0043) in the whole app, signed in, against a fake Worker and a
// fake of the phone's checklist. Proves + › Gym and more leads to the set-up page and saves for one
// day, that it can be changed and deleted from My rhythm with Undo, that dates past the week are
// listed, and that its list goes through Head out to "I'm there", also when that was said on the
// banner over it. The rules are tested in test/view/commitment_setup_test.dart.

import 'package:ankr/add/camera.dart';
import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/alarms/routine_plan.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/links/app_links.dart';
import 'package:ankr/main.dart';
import 'package:ankr/ui/press.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;

import '../support/any_time_runs.dart';
import '../support/fakes.dart';
import 'add_page_test.dart' show FakeCamera;
import 'today_page_test.dart'
    show MovingClock, monday, mondayAnswer, pressLabelled, zone;

void main() {
  initTimeZones();

  late AppServices services;
  late FakePhoneReady phone;

  /// Monday 2:22 pm; the gym on every day, the wake alarm at 7:45.
  Future<void> open(
    WidgetTester tester, {
    List<Commitment> more = const [],
    bool paused = false,
    String? link,
    ReadyRun? run,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': <String, Object>{},
      }
      ..routes['/api/days/$monday'] = mondayAnswer()
      ..routes['/api/routines'] = defaultRoutines
          .copyWith(
            paused: paused,
            wake: defaultRoutines.wake.copyWith(on: true),
            commitments: [
              defaultRoutines.commitments.single.copyWith(days: everyDay),
              ...more,
            ],
          )
          .toJson();
    phone = FakePhoneReady(run);
    var pending = link;
    services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(mondayAt('14:22')),
      newCamera: () => FakeCamera(const CameraLive()),
      takeLink: () async {
        final l = pending;
        pending = null;
        return l;
      },
      listenLinks: (_) {},
      phoneReady: phone,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Finder starting(String label) => find.byWidgetPredicate(
    (w) => w is Press && (w.label?.startsWith(label) ?? false),
  );

  List<Commitment> saved() =>
      services.outbox.local.whereType<RoutinesItem>().last.routines.commitments;

  testWidgets('from the + button in the afternoon it is for today', (
    tester,
  ) async {
    await open(tester);
    await tap(
      tester,
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Add a log',
      ),
    );
    await tap(tester, find.text('Gym and more'));
    await tap(tester, starting('Be somewhere on time'));
    expect(find.text('Today, Monday Dec 14'), findsOneWidget);
    expect(find.text('Alarm rings today'), findsOneWidget);
    await tap(tester, find.text('Set for today'));
    expect(saved().last.date, monday);
    // What the phone is handed: an alarm still to ring, before a start still to come.
    final alarms =
        routinePlanFor(
              services.outbox.latestRoutines!,
              zone: zone,
              now: mondayAt('14:22'),
            )['alarms']!
            as List;
    final mine = alarms.firstWhere((a) => (a as Map)['oneTime'] == true) as Map;
    expect(mine['day'], monday);
    expect(mine['at'], greaterThanOrEqualTo(mondayAt('14:22')));
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('from the + button: tomorrow at 3, just once, and Undo', (
    tester,
  ) async {
    await open(tester);
    await tap(
      tester,
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Add a log',
      ),
    );
    await tap(tester, find.text('Gym and more'));
    await tap(tester, starting('Be somewhere on time'));
    await tap(tester, starting('Tue'));
    expect(find.text('Tomorrow, Tuesday Dec 15'), findsOneWidget);
    await tap(tester, pressLabelled('Earlier'));
    expect(find.text('ALSO ON TUESDAY'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'movie');
    await tester.pumpAndSettle();
    await tap(tester, find.text('No gym Tue'));
    expect(
      find.text('Off this Tuesday only. Its alarm won’t ring.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Set for tomorrow'));
    final c = saved().last;
    expect((c.name, c.date, c.startMinutes), ('Movie', '2026-12-15', 15 * 60));
    expect(c.skips, ['gym']);
    expect(find.text('Set for tomorrow at 3:00'), findsOneWidget);
    await tap(tester, find.text('Undo'));
    expect(saved().map((c) => c.id), ['gym']);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('back without setting it saves nothing', (tester) async {
    await open(tester);
    await tap(tester, pressLabelled('My rhythm settings'));
    await tap(tester, pressLabelled('Add a commitment to Monday'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('My rhythm'), findsOneWidget);
    expect(services.outbox.local.whereType<RoutinesItem>(), isEmpty);
  });

  testWidgets('says so while all alerts are paused', (tester) async {
    await open(tester, paused: true);
    await tap(tester, pressLabelled('My rhythm settings'));
    await tap(tester, pressLabelled('Add a commitment to Monday'));
    expect(find.textContaining('All alerts are paused'), findsOneWidget);
  });

  testWidgets('the date picker takes it past this week, to Later on', (
    tester,
  ) async {
    await open(tester, more: [movie(date: '2026-12-31')]);
    await tap(tester, pressLabelled('My rhythm settings'));
    expect(find.text('Dec 31'), findsOneWidget);
    await tap(tester, find.text('Movie'));
    expect(find.text('Thursday Dec 31'), findsOneWidget);
    await tap(tester, pressLabelled('Another date'));
    await tap(tester, find.text('30'));
    await tap(tester, find.text('OK'));
    expect(find.text('Wednesday Dec 30'), findsOneWidget);
    await tap(tester, find.text('Save'));
    expect(saved().last.date, '2026-12-30');
    expect(find.text('Dec 30'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('from My rhythm it is deleted in two taps, with Undo', (
    tester,
  ) async {
    await open(tester, more: [movie()]);
    await tap(tester, pressLabelled('My rhythm settings'));
    await tap(tester, starting('Tuesday'));
    await tap(tester, starting('3 pm, Movie'));
    await tester.dragUntilVisible(
      find.text('Delete'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Tap again to delete'));
    expect(saved().map((c) => c.id), ['gym']);
    expect(find.text('Movie'), findsNothing);
    await tap(tester, find.text('Undo'));
    expect(saved().map((c) => c.id), ['gym', 'movie']);
    await tester.pump(const Duration(seconds: 8));
  });

  group('its list', () {
    ReadyRun run({Map<String, ReadyStatus> statuses = const {}}) => gymRun(
      startAt: mondayAt('15:15'),
      leaveAt: mondayAt('14:42'),
      oneTime: true,
      statuses: statuses,
    );
    const ready = {
      'teeth': ReadyStatus.done,
      'clothes': ReadyStatus.done,
      'water': ReadyStatus.done,
      'bag': ReadyStatus.done,
      'out': ReadyStatus.done,
    };
    const link = 'ankr://app/ready?run=r1';

    Future<void> swipe(WidgetTester tester, String title, double dx) async {
      await tester.drag(find.text(title), Offset(dx, 0));
      await tester.pumpAndSettle();
    }

    testWidgets('counts to leaving, and Head out is the end of it', (
      tester,
    ) async {
      await open(
        tester,
        link: link,
        run: run(statuses: ready),
      );
      expect(find.text('min\nuntil you leave'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(find.text('at 2:42'), findsOneWidget);
      expect(find.text("I'm there"), findsNothing);
      await swipe(tester, 'Head out', -300);
      expect(phone.steps, isEmpty, reason: 'nothing to skip');
      await swipe(tester, 'Head out', 300);
      expect(phone.steps, ['done']);
      expect(find.text('On your way.'), findsOneWidget);
      expect(find.text('Left 2:40, 2 min early.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('On your way.'), findsNothing);
    });

    testWidgets('not left after all: Undo goes back to the list', (
      tester,
    ) async {
      await open(
        tester,
        link: link,
        run: run(statuses: ready),
      );
      await swipe(tester, 'Head out', 300);
      await tap(tester, find.text('Undo'));
      expect(phone.steps, ['done', 'reopen']);
      expect(find.text('min\nuntil you leave'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Head out'), findsOneWidget, reason: 'still open');
    });

    testWidgets('changing when it starts moves leaving with it', (
      tester,
    ) async {
      await open(tester, link: link, run: run());
      await tap(tester, find.text('at 2:42'));
      expect(find.text('3:15 pm', findRichText: true), findsOneWidget);
      await tap(tester, find.bySemanticsLabel('Later'));
      expect(find.text('Leave by 2:47 · Right on time'), findsOneWidget);
      await tap(tester, find.text('Set the time'));
      expect(phone.steps, ['retime 5']);
      expect(find.text('at 2:47'), findsOneWidget);
    });

    testWidgets('Head out tapped early is only made current', (tester) async {
      await open(tester, link: link, run: run());
      await tap(tester, find.text('Head out'));
      expect(phone.steps, ['leave']);
      expect(find.text('min\nuntil you leave'), findsOneWidget);
    });

    testWidgets('heading out on the banner shows in the open list', (
      tester,
    ) async {
      await open(tester, link: link, run: run());
      await phone.act('r1', ReadyAction.headOut);
      await tester.pumpAndSettle();
      expect(find.text('min\nuntil you leave'), findsOneWidget);
      services.linkOpened(parseAppLink(link)!);
      await tester.pumpAndSettle();
      expect(find.text('On your way.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
