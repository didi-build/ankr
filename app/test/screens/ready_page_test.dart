// Seam: the get-ready checklist (lib/screens/ready/) in the whole app, opened by a commitment
// alarm's Start link (ankr://app/ready?run=…), against a fake of the phone's checklist
// (CommitmentRun.java's steps, played in Dart). Proves the link opens it over Today, swipes and
// taps reach the phone and redraw from its answer, the arrival ends it, Done closes it, and
// leaving the app floats it over other apps until the app is back.

import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/main.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import 'today_page_test.dart' show MovingClock, at, zone;

void main() {
  initTimeZones();

  late FakePhoneReady phone;
  late AppServices services;

  Future<void> open(WidgetTester tester, {String? link}) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var pending = link ?? 'ankr://app/ready?run=r1';
    services = AppServices(
      client: FakeServer().client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(at('2026-12-14T08:00')),
      takeLink: () async {
        final l = pending;
        pending = '';
        return l.isEmpty ? null : l;
      },
      listenLinks: (_) {},
      phoneReady: phone,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester, String title, double dx) async {
    await tester.drag(find.text(title), Offset(dx, 0));
    await tester.pumpAndSettle();
  }

  setUp(() {
    phone = FakePhoneReady(gymRun(startAt: at('2026-12-14T08:30')));
  });

  testWidgets('Start opens the checklist over Today', (tester) async {
    await open(tester);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('min\nuntil gym'), findsOneWidget);
    expect(find.text('at 8:30'), findsOneWidget);
    expect(find.text('Brush my teeth'), findsOneWidget);
    expect(find.text('NOW · '), findsOneWidget);
    expect(find.text('0 of 5'), findsNothing, reason: 'rich text');
    expect(find.text('5 min ahead'), findsOneWidget);
    expect(find.text("I'm at the gym"), findsOneWidget);
  });

  testWidgets(
    'leaving the app floats the checklist; coming back reads it again',
    (tester) async {
      await open(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(phone.floating, 'r1');

      // Done on the floating card while away: the phone's checklist moved on.
      await phone.act('r1', ReadyAction.done);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(phone.floating, isNull);
      expect(find.text('8 min ahead'), findsOneWidget);
      expect(find.text('5 min ahead'), findsNothing);
    },
  );

  testWidgets('swipe right is done, left is skip, a tap brings a task back', (
    tester,
  ) async {
    await open(tester);
    await swipe(tester, 'Brush my teeth', 300);
    expect(phone.steps, ['done']);
    expect(find.text('8 min ahead'), findsOneWidget);
    await swipe(tester, 'Put on gym clothes', -300);
    expect(phone.steps, ['done', 'skip']);
    expect(find.text('13 min ahead'), findsOneWidget);
    await tester.tap(find.text('Put on gym clothes'));
    await tester.pumpAndSettle();
    expect(phone.steps.last, 'pick clothes');
    expect(find.text('8 min ahead'), findsOneWidget);
  });

  testWidgets('the current task shows its small items under its name', (
    tester,
  ) async {
    final r = phone.run!;
    phone.run = ReadyRun(
      id: r.id,
      name: r.name,
      startAt: r.startAt,
      tasks: [
        ReadyTask(
          id: r.tasks.first.id,
          name: r.tasks.first.name,
          minutes: r.tasks.first.minutes,
          status: ReadyStatus.open,
          items: const ['Floss', 'Mouthwash'],
        ),
        ...r.tasks.skip(1),
      ],
      current: r.current,
      done: false,
      arrivedAt: null,
      noGym: false,
    );
    await open(tester);
    expect(find.text('· Floss'), findsOneWidget);
    expect(find.text('· Mouthwash'), findsOneWidget);
  });

  testWidgets('a done task swiped left shows Not done, which opens it again', (
    tester,
  ) async {
    await open(tester);
    await swipe(tester, 'Brush my teeth', 300);
    expect(phone.steps, ['done']);
    expect(find.text('Not done'), findsNothing);
    await swipe(tester, 'Brush my teeth', -200);
    await tester.tap(find.text('Not done'));
    await tester.pumpAndSettle();
    expect(phone.steps, ['done', 'undo teeth']);
    expect(find.text('5 min ahead'), findsOneWidget);
    expect(find.text('Not done'), findsNothing);
  });

  testWidgets('the arrival is acknowledged, then the page closes itself', (
    tester,
  ) async {
    phone.run = gymRun(
      startAt: at('2026-12-14T08:30'),
      statuses: {
        for (final id in ['teeth', 'clothes', 'water', 'bag', 'out'])
          id: ReadyStatus.done,
      },
    );
    await open(tester);
    expect(find.textContaining('GYM AT 8:30 · 30 MIN LEFT'), findsOneWidget);
    await swipe(tester, "I'm at the gym", 300);
    expect(phone.steps, ['done']);
    expect(find.text('At the gym.'), findsOneWidget);
    expect(find.text('Arrived 8:14, 16 min early.'), findsOneWidget);
    expect(find.text('Done'), findsNothing, reason: 'no page to close');
    await tester.pump(const Duration(milliseconds: 1800));
    await tester.pumpAndSettle();
    expect(find.text('At the gym.'), findsNothing);
    expect(services.readyRun.value, isNull);
  });

  testWidgets('a run the phone no longer has opens nothing', (tester) async {
    await open(tester, link: 'ankr://app/ready?run=gone');
    expect(find.text('Brush my teeth'), findsNothing);
    expect(services.readyRun.value, isNull);
  });
}
