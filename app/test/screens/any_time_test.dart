// Seam: going to the gym, getting ready or something else at any time (ADR 0042) in the whole app,
// signed in, against a fake Worker and a fake of the phone's checklist. Proves "Gym and more"
// behind the + button leads to the list, to a run set for later today or to one logged with only
// its time, that a set one can be moved and taken off from Today with Undo, and that steps done in
// the morning reach the phone as done. And that "Get ready now" (ADR 0044) starts a routine at once
// against a time, without the steps left out, even when it doesn't fit.

import 'package:ankr/add/camera.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/main.dart';
import 'package:ankr/ui/press.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;

import '../support/any_time_runs.dart';
import '../support/fakes.dart';
import 'add_page_test.dart' show FakeCamera;
import 'today_page_test.dart' show MovingClock, monday, mondayAnswer, zone;

void main() {
  initTimeZones();

  late FakeServer server;
  late FakePhoneReady phone;
  late AppServices services;
  late MovingClock clock;

  final morning = usualGym(
    skipped: true,
    done: {'teeth': '08:04', 'clothes': '08:09'},
  );

  Future<void> open(WidgetTester tester, List<DayRun> runs) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': <String, Object>{},
      }
      ..routes['/api/days/$monday'] = mondayAnswer()
      ..routes['/api/routines'] = defaultRoutines.toJson()
      ..routes['/api/runs'] = {
        'from': monday,
        'to': monday,
        'runs': [for (final r in runs) asAnswered(r)],
      };
    phone = FakePhoneReady(null);
    services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: clock = MovingClock(mondayAt('14:22')),
      newCamera: () => FakeCamera(const CameraLive()),
      takeLink: () async => null,
      listenLinks: (_) {},
      phoneReady: phone,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  /// A row by its title.
  Finder row(String title) => find.byWidgetPredicate(
    (w) => w is Press && (w.label?.startsWith('$title. ') ?? false),
  );

  Future<void> openMore(WidgetTester tester) async {
    await tap(
      tester,
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Add a log',
      ),
    );
    await tap(tester, find.text('Gym and more'));
  }

  DayRun saved() => services.outbox.local.whereType<RunItem>().last.run;

  testWidgets('the camera rests while the switch is on Gym and more', (
    tester,
  ) async {
    await open(tester, const []);
    await openMore(tester);
    expect(find.text('What are you having?'), findsNothing);
    expect(find.byKey(const ValueKey('live')), findsNothing);
    await tap(tester, find.text('Food'));
    expect(find.byKey(const ValueKey('live')), findsOneWidget);
  });

  testWidgets('Go now opens the list with this morning’s steps done', (
    tester,
  ) async {
    await open(tester, [morning]);
    await openMore(tester);
    await tap(tester, row('Gym'));
    expect(find.text('2 of 5 steps already done'), findsOneWidget);
    await tap(tester, row('Go now'));

    final tasks = (phone.begun.single['tasks']! as List)
        .cast<Map<String, Object?>>();
    expect(
      [for (final t in tasks) t['doneAt']],
      // "Mental preparation" is never done from before (ADR 0054).
      [null, mondayAt('08:04'), mondayAt('08:09'), null, null, null],
    );
    expect(find.text('Done this morning'), findsOneWidget);
    expect(find.text('no set time'), findsOneWidget);
    expect(find.textContaining('until gym'), findsNothing);

    await tester.drag(find.text('Brush my teeth'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Do again'));
    expect(phone.steps.single, contains('teeth'));
  });

  testWidgets('Getting ready goes on its own, without a gym', (tester) async {
    await open(tester, const []);
    await openMore(tester);
    await tap(tester, row('Getting ready'));
    await tap(tester, row('Start now'));
    expect((phone.begun.single['once']! as Map)['of'], 'routine');
    expect(find.text('Brush my teeth'), findsOneWidget);
    expect(find.text("I'm at the gym"), findsNothing);
  });

  group('Get ready now (ADR 0044)', () {
    Finder press(String label) =>
        find.byWidgetPredicate((w) => w is Press && w.label == label);

    Future<void> openNow(WidgetTester tester, List<DayRun> runs) async {
      await open(tester, runs);
      await openMore(tester);
      await tap(tester, press('Get ready now, 10 minutes'));
    }

    testWidgets('a step left out, then the list opens on the time', (
      tester,
    ) async {
      await openNow(tester, const []);
      expect(find.text('by 2:32 pm'), findsOneWidget);
      // Every list starts with it, so it can't be left out.
      expect(find.text('Mental preparation'), findsOneWidget);
      expect(press('Mental preparation, 5 min. Leave it out'), findsNothing);
      await tap(tester, press('Brush my teeth, 3 min. Leave it out'));
      expect(find.text('Put back'), findsOneWidget);
      await tap(tester, find.text('Start'));

      final alarm = phone.begun.single;
      expect(alarm['startAt'], mondayAt('14:32'));
      expect((alarm['once']! as Map)['aim'], 'ready');
      final [prep as Map, teeth as Map, ...] = alarm['tasks']! as List;
      expect((prep['id'], prep['leftOut']), ('prep', null));
      expect((teeth['id'], teeth['leftOut']), ('teeth', true));
      expect(find.textContaining('left to get ready'), findsOneWidget);
      expect(find.text("I'm ready"), findsOneWidget);
      expect(find.text('by 2:32'), findsOneWidget);
      expect(find.text('Get ready now'), findsNothing);
    });

    testWidgets('with a trip that is too long it still starts', (tester) async {
      await openNow(tester, const []);
      await tap(tester, find.text('Be there in'));
      expect(find.text('The trip alone takes 15 min'), findsOneWidget);
      await tap(tester, find.text('Start anyway'));
      expect(phone.begun.single['leaveAt'], mondayAt('14:17'));
      expect(find.textContaining('past leaving'), findsOneWidget);
      expect(find.text('Head out'), findsOneWidget);
      expect(find.text("I'm there"), findsNothing);
    });

    testWidgets('back leaves the + page as it was', (tester) async {
      await openNow(tester, const []);
      await tap(tester, press('Back'));
      expect(find.text('What are you up to?'), findsOneWidget);
      expect(phone.begun, isEmpty);
    });
  });

  testWidgets('Later today: set, moved, and taken off with Undo', (
    tester,
  ) async {
    await open(tester, [morning]);
    await openMore(tester);
    await tap(tester, row('Gym'));
    await tap(tester, row('Later today'));
    expect(
      find.text('Alarm rings at 3:03, with 22 min of steps left'),
      findsOneWidget,
    );
    await tap(tester, find.text('Set for today'));
    expect(startOfRun(saved()), mondayAt('15:30'));
    expect(saved().body['rangAt'], 0);
    expect(find.text('Gym set for 3:30'), findsOneWidget);
    expect(find.text('Today only · alarm at 3:03'), findsOneWidget);

    final id = saved().id;
    clock.at += 1000;
    await tap(tester, find.text('Today only · alarm at 3:03'));
    await tap(tester, row('Change the time'));
    await tap(
      tester,
      find.byWidgetPredicate((w) => w is Press && w.label == 'Later'),
    );
    await tap(tester, find.text('Set for today'));
    expect((saved().id, startOfRun(saved())), (id, mondayAt('15:45')));

    await tap(tester, find.text('Today only · alarm at 3:18'));
    await tap(tester, find.text('Take off today'));
    expect(find.text('Today only · alarm at 3:18'), findsWidgets);
    await tap(tester, find.text('Tap again to take off'));
    expect(find.text('Gym taken off today'), findsOneWidget);
    expect(find.text('Today only · alarm at 3:18'), findsNothing);
    await tap(tester, find.text('Undo'));
    expect(find.text('Today only · alarm at 3:18'), findsOneWidget);
    // The notice's own timers.
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('I already went logs only the time', (tester) async {
    await open(tester, const []);
    await openMore(tester);
    await tap(tester, row('Gym'));
    await tap(tester, row('I already went'));
    await tap(
      tester,
      find.byWidgetPredicate((w) => w is Press && w.label == 'Earlier'),
    );
    await tap(tester, find.text('Log gym'));
    expect(saved().body['arrivedAt'], mondayAt('14:20'));
    expect(saved().body['tasks'], isEmpty);
    expect(find.text('Gym logged'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('Something else needs only a name', (tester) async {
    await open(tester, const []);
    await openMore(tester);
    await tap(tester, find.text('Something else…'));
    await tester.enterText(find.byType(TextField), ' a walk ');
    await tap(tester, find.text('Next'));
    await tap(tester, row('Start now'));
    expect((saved().body['plan']! as Map)['name'], 'A walk');
    expect(saved().body['arrivedAt'], mondayAt('14:22'));
    expect(phone.begun, isEmpty);
    expect(find.text('A walk'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
  });
}

int startOfRun(DayRun run) => (run.body['plan']! as Map)['startAt']! as int;
