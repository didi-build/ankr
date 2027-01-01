// Seam: choosing when to eat (ADR 0047) through the whole app, against a fake Worker and a fake of the
// phone's checklist: asked while setting something up for tomorrow and by Get ready now, changed on the
// live list, and logging as the way the eating step is done, on the list and on the header.

import 'package:ankr/add/camera.dart';
import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/main.dart';
import 'package:ankr/screens/add/viewfinder.dart';
import 'package:ankr/screens/ready/ready_header.dart';
import 'package:ankr/screens/ready/ready_screen.dart';
import 'package:ankr/ui/press.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/any_time_runs.dart' show mondayAt;
import '../support/fakes.dart';
import 'add_page_test.dart' show FakeCamera;
import 'today_page_test.dart' show MovingClock, pressLabelled, zone;

/// An appointment at 10, leaving at 9:25, on a morning with nothing eaten yet.
ReadyRun appointment({EatWay way = EatWay.before}) {
  ReadyTask task(String id, String name, int minutes) =>
      ReadyTask(id: id, name: name, minutes: minutes, status: ReadyStatus.open);
  final tasks = [
    if (way == EatWay.before) task(eatStepId, 'Eat breakfast', 20),
    task('teeth', 'Brush my teeth', 3),
    task('clothes', 'Put on clothes', 7),
  ];
  return ReadyRun(
    id: 'r1',
    name: 'Appointment',
    startAt: mondayAt('10:00'),
    startedAt: mondayAt('08:55'),
    endAt: mondayAt('11:00'),
    leaveAt: mondayAt('09:25'),
    tasks: tasks,
    current: tasks.first.id,
    done: false,
    oneTime: true,
  );
}

void main() {
  initTimeZones();

  late FakePhoneReady phone;
  late AppServices services;

  Future<void> open(WidgetTester tester, {ReadyRun? run, String? link}) async {
    tester.view
      ..physicalSize = const Size(400, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    phone = FakePhoneReady(run);
    var pending = link;
    final server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': <String, Object>{},
      }
      ..routes['/api/routines'] = defaultRoutines.toJson();
    services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(mondayAt('08:55')),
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

  Future<void> openMore(WidgetTester tester) async {
    await tap(
      tester,
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Add a log',
      ),
    );
    await tap(tester, find.text('Gym and more'));
  }

  const listLink = 'ankr://app/ready?run=r1';

  testWidgets('the night before: the answer moves the alarm, and is saved', (
    tester,
  ) async {
    await open(tester);
    await openMore(tester);
    await tap(tester, starting('Be somewhere on time'));
    await tap(tester, starting('Tue'));
    // At 3 pm no meal lands on it.
    expect(find.text('Before I go'), findsNothing);
    for (var i = 0; i < 20; i++) {
      await tap(tester, pressLabelled('Earlier'));
    }
    expect(find.text('Breakfast'), findsOneWidget);
    Commitment? saved() => services.outbox.local
        .whereType<RoutinesItem>()
        .lastOrNull
        ?.routines
        .commitments
        .where((c) => c.date != null)
        .firstOrNull;
    await tap(tester, pressLabelled('More: Time to eat'));
    expect(find.text('25 min'), findsOneWidget);
    await tap(tester, starting('Bring it with me'));
    expect(find.text('Time to eat'), findsNothing);
    expect(find.text('Time to pack'), findsOneWidget);
    await tap(tester, starting('Before I go'));
    await tap(tester, find.text('Set for tomorrow'));
    // After "Mental preparation", which opens every list (ADR 0054).
    final [prep, first, ...] = saved()!.tasks;
    expect(prep.id, prepId);
    expect((first.id, first.name, first.minutes), ('eat', 'Eat breakfast', 25));
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('Get ready now asks, and says what fits', (tester) async {
    await open(tester);
    await openMore(tester);
    await tap(tester, starting('Get ready now, 20 minutes'));
    expect(find.text('When will you eat?'), findsOneWidget);
    expect(find.textContaining('min too long'), findsOneWidget);
    await tap(tester, starting('Bring it with me'));
    await tap(tester, pressLabelled('More: Time to pack'));
    await tap(tester, find.text('Start anyway'));
    final tasks = phone.begun.single['tasks']! as List;
    final pack = tasks.last as Map;
    expect((pack['id'], pack['minutes']), ('pack', 10));
  });

  testWidgets('on the live list Change says where each answer leaves you', (
    tester,
  ) async {
    await open(
      tester,
      run: appointment(way: EatWay.later),
      link: listLink,
    );
    expect(find.textContaining('Not decided yet'), findsOneWidget);
    await tap(tester, starting('Breakfast'));
    expect(find.text('right on time'), findsOneWidget);
    expect(find.text('15 min ahead'), findsOneWidget);
    // No number on putting it off.
    expect(pressLabelled('I’ll decide later'), findsOneWidget);
    await tap(tester, starting('Before I go'));
    await tap(tester, find.text('Set'));
    expect(phone.steps, ['eat before Eat breakfast 20']);
    expect(find.text('Eat breakfast'), findsOneWidget);
    expect(find.textContaining('Before I go, ~20 min'), findsOneWidget);

    // Bringing it instead, with longer to pack.
    await tap(tester, starting('Breakfast'));
    await tap(tester, starting('Bring it with me'));
    await tap(tester, pressLabelled('More: Time to pack'));
    expect(find.text('10 min ahead'), findsOneWidget);
    await tap(tester, find.text('Set'));
    expect(phone.steps.last, 'eat bring Pack something to eat 10');
    expect(find.textContaining('Bringing it with me, ~10 min'), findsOneWidget);
  });

  testWidgets('swiped right, eating opens Log food; logged, it is finished', (
    tester,
  ) async {
    await open(tester, run: appointment(), link: listLink);
    await tester.drag(find.text('Eat breakfast'), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(find.byType(ReadyScreen), findsNothing);
    expect(find.byType(Viewfinder), findsOneWidget);
    expect(phone.steps, isEmpty);

    await tap(tester, pressLabelled('No photo'));
    await tap(tester, find.text('Save'));
    expect(phone.steps, ['ate 0']);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final header = find.byType(ReadyHeader);
    expect(find.text('Eating breakfast'), findsOneWidget);
    // It can't be brought along any more, only finished.
    await tester.drag(header, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(phone.steps, ['ate 0']);
    await tester.drag(header, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(phone.steps, ['ate 0', 'done']);
    expect(find.text('Brush my teeth'), findsOneWidget);
  });

  testWidgets(
    'on the header: right opens Log food and it stays, left brings it',
    (tester) async {
      await open(tester, run: appointment());
      final header = find.byType(ReadyHeader);
      await tester.drag(header, const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(find.byType(Viewfinder), findsOneWidget);
      expect(phone.steps, isEmpty);
      expect(tester.getTopLeft(find.text('Eat breakfast')).dx, lessThan(200));
      await tester.drag(header, const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(phone.steps, ['skip']);
    },
  );
}
