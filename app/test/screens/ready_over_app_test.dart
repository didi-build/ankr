// Seam: the running get-ready list over the whole app (ADR 0045), signed in, against a fake Worker
// and a fake of the phone's checklist. Proves the list shrinks into a header that stays on every
// screen (setup pages too), that the header swipes and opens the list, that Log food is reached and
// shown from the list and from outside with the list open, and that leaving the app floats the list
// either way, but not over the photo picker.

import 'dart:async';
import 'dart:typed_data';

import 'package:ankr/add/camera.dart';
import 'package:ankr/add/photo_picker.dart';
import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/links/app_links.dart';
import 'package:ankr/main.dart';
import 'package:ankr/screens/add/add_page.dart';
import 'package:ankr/screens/add/viewfinder.dart';
import 'package:ankr/screens/commitment_setup.dart';
import 'package:ankr/screens/days/days_page.dart';
import 'package:ankr/screens/ready/ready_header.dart';
import 'package:ankr/screens/ready/ready_screen.dart';
import 'package:ankr/shell/routes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import 'add_page_test.dart' show FakeCamera;
import 'today_page_test.dart' show MovingClock, at, pressLabelled, zone;

/// The phone's photo library, open until [answer] completes.
class SlowPicker implements PhotoPicker {
  // Made in the test's own (fake) time.
  late final answer = Completer<Uint8List?>();

  @override
  Future<Uint8List?> fromLibrary() => answer.future;

  @override
  Future<Uint8List?> fromCameraApp() => answer.future;
}

void main() {
  initTimeZones();

  late FakePhoneReady phone;
  late SlowPicker picker;
  late AppServices services;

  final header = find.byType(ReadyHeader);
  final list = find.byType(ReadyScreen);

  Finder tab(String label) => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  );

  setUp(() {
    phone = FakePhoneReady(gymRun(startAt: at('2026-12-14T08:30')));
    picker = SlowPicker();
  });

  Future<void> open(WidgetTester tester, {String? link}) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 30);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var pending = link;
    services = AppServices(
      client:
          (FakeServer()
                ..routes['/api/routines'] = (
                  200,
                  {'routines': defaultRoutines.toJson()},
                ))
              .client,
      baseUrl: Uri.parse('https://ankr.test'),
      credentials: FakeCredentials(),
      tokens: MemoryTokenStore()..token = 'kept',
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(at('2026-12-14T08:00')),
      takeLink: () async {
        final l = pending;
        pending = null;
        return l;
      },
      listenLinks: (_) {},
      newCamera: () => FakeCamera(const CameraLive()),
      picker: picker,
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

  Future<void> hide(WidgetTester tester) async {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  }

  Future<void> show(WidgetTester tester) async {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  const listLink = 'ankr://app/ready?run=r1';

  testWidgets('with no list running there is no header', (tester) async {
    phone.run = null;
    await open(tester);
    expect(header, findsNothing);
  });

  testWidgets('the app opened while a list runs shows it on every screen', (
    tester,
  ) async {
    await open(tester);
    expect(list, findsNothing);
    expect(header, findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('min until gym'), findsOneWidget);
    expect(find.text('Brush my teeth'), findsOneWidget);

    await tap(tester, tab('Days'));
    expect(find.byType(DaysPage), findsOneWidget);
    expect(header, findsOneWidget);
    await tap(tester, tab('Add a log'));
    expect(find.byType(AddPage), findsOneWidget);
    expect(header, findsOneWidget);
    // The page starts under it, with no second gap for the status bar.
    expect(
      tester.getTopLeft(find.byType(AddPage)).dy,
      tester.getBottomLeft(header).dy,
    );
    await tap(tester, find.text('Gym and more'));
    await tap(tester, find.text('Be somewhere on time'));
    expect(find.byType(CommitmentSetupPage), findsOneWidget);
    expect(header, findsOneWidget);
  });

  testWidgets('the arrow and Back shrink the list; a tap opens it again', (
    tester,
  ) async {
    await open(tester, link: listLink);
    expect(list, findsOneWidget);
    expect(header, findsNothing);
    await tap(tester, find.bySemanticsLabel('Shrink the list'));
    expect(list, findsNothing);
    await tap(tester, header);
    expect(list, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(list, findsNothing);
    expect(header, findsOneWidget);
    expect(phone.steps, isEmpty);
  });

  testWidgets('swiped right the task is done, left it is skipped', (
    tester,
  ) async {
    await open(tester);
    await tester.drag(header, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(phone.steps, ['done']);
    expect(find.text('Put on gym clothes'), findsOneWidget);
    await tester.drag(header, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(phone.steps, ['done', 'skip']);
    expect(find.text('Fill my water bottle'), findsOneWidget);
    expect(list, findsNothing);
  });

  testWidgets('with small items open, swiping right opens the list', (
    tester,
  ) async {
    phone.run = gymRun(
      startAt: at('2026-12-14T08:30'),
      items: const {
        'teeth': [ReadyItem('Floss')],
      },
    );
    await open(tester);
    await tester.drag(header, const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(phone.steps, isEmpty);
    expect(list, findsOneWidget);
  });

  testWidgets('the last swipe is acknowledged, then the header is gone', (
    tester,
  ) async {
    phone.run = gymRun(
      startAt: at('2026-12-14T08:30'),
      leaveAt: at('2026-12-14T08:20'),
      current: leave,
    );
    await open(tester);
    // Nothing to skip on heading out.
    await tester.drag(header, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(phone.steps, isEmpty);
    await tester.drag(header, const Offset(300, 0));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('On your way.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('On your way.'), findsNothing);
    expect(header, findsNothing);
  });

  testWidgets('Log food on the list opens the camera under the header', (
    tester,
  ) async {
    await open(tester, link: listLink);
    await tap(tester, find.text('Log food'));
    expect(list, findsNothing);
    expect(find.byType(Viewfinder), findsOneWidget);
    expect(header, findsOneWidget);
  });

  testWidgets('Log food from outside shrinks an open list', (tester) async {
    await open(tester, link: listLink);
    services.links.put(const AppLink(AppPage.add));
    await tester.pumpAndSettle();
    expect(list, findsNothing);
    expect(find.byType(Viewfinder), findsOneWidget);
  });

  testWidgets('an open setup page gives way to what is asked for', (
    tester,
  ) async {
    await open(tester);
    Future<void> setup() async {
      await tap(tester, find.text('Gym and more'));
      await tap(tester, find.text('Be somewhere on time'));
      expect(find.byType(CommitmentSetupPage), findsOneWidget);
    }

    await tap(tester, tab('Add a log'));
    await setup();
    await tap(tester, header);
    expect(find.byType(CommitmentSetupPage), findsNothing);
    expect(list, findsOneWidget);
    services.links.put(const AppLink(AppPage.add));
    await tester.pumpAndSettle();
    await setup();
    services.links.put(const AppLink(AppPage.today));
    await tester.pumpAndSettle();
    expect(find.byType(CommitmentSetupPage), findsNothing);
  });

  testWidgets('leaving the app floats the small list; coming back reads it', (
    tester,
  ) async {
    await open(tester);
    await hide(tester);
    expect(phone.floating, 'r1');
    await phone.act('r1', ReadyAction.done);
    await show(tester);
    expect(phone.floating, isNull);
    expect(find.text('Put on gym clothes'), findsOneWidget);
  });

  testWidgets('it does not float over the photo library', (tester) async {
    await open(tester, link: 'ankr://app/add');
    await tap(tester, pressLabelled('Choose from photos'));
    await hide(tester);
    expect(phone.floating, isNull);
    picker.answer.complete(null);
    await show(tester);
    await hide(tester);
    expect(phone.floating, 'r1');
    await show(tester);
  });

  testWidgets('over at its end, the header goes by itself', (tester) async {
    phone.run = gymRun(
      startAt: at('2026-12-14T08:30'),
      endAt: at('2026-12-14T09:30'),
    );
    await open(tester);
    expect(header, findsOneWidget);
    phone.run = null;
    await tester.pump(const Duration(minutes: 91));
    await tester.pumpAndSettle();
    expect(header, findsNothing);
  });
}
