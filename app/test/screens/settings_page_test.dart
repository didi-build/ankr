// Seam: My rhythm and its Account sheet wired to data (widget: the whole app, signed in, with fakes
// for the Worker, the phone's Downloads and browser, and a fixed clock). Proves it opens from
// Today's sliders, shows the saved settings, saves a change at once, goes back (and says so) when a
// save fails, and returns to Today; and that the Account sheet exports, opens Privacy, closes on
// back or a drag, signs out, and deletes only after the staged hold. What each switch does is
// lib/view/rhythm.dart's business, unit-tested in test/view/rhythm_test.dart.

import 'package:ankr/alarms/phone_alarms.dart';
import 'package:ankr/view/rhythm.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/main.dart';
import 'package:ankr/screens/settings/settings_page.dart';
import 'package:ankr/ui/account_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:ankr/ui/person_button.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import 'today_page_test.dart'
    show MovingClock, at, monday, mondayAnswer, pressLabelled, zone;

void main() {
  initTimeZones();

  late FakeServer server;
  late AppServices services;
  late List<(String, String, int)> saved;
  late List<Uri> opened;
  late FakePhoneAlarms phone;

  setUp(() {
    phone = FakePhoneAlarms();
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': {'nudgesOn': true, 'nudgeAfterMinutes': 180},
      }
      ..routes['/api/account'] = {'email': 'person@example.test', 'name': 'Sam'}
      ..routes['/api/alerts'] = {'saved': true}
      ..routes['/api/account/export'] = [80, 75, 3, 4]
      ..headers['/api/account/export'] = {
        'content-disposition':
            'attachment; filename="ankr-export-2026-12-14.zip"',
      }
      ..routes['DELETE /api/account'] = {'deleted': true}
      ..routes['/api/days/$monday'] = mondayAnswer();
  });

  Finder toggle(String label) => find.byWidgetPredicate(
    (w) =>
        w is Semantics &&
        w.properties.label == label &&
        w.properties.toggled != null,
  );

  bool isOn(WidgetTester tester, String label) =>
      tester.widget<Semantics>(toggle(label)).properties.toggled!;

  Future<void> openSettings(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    saved = [];
    opened = [];
    services = AppServices(
      saveDownload: (name, mime, bytes) async {
        saved.add((name, mime, bytes.length));
        return 'Downloads';
      },
      openUrl: (url) async {
        opened.add(url);
        return true;
      },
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
      phoneAlarms: phone,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the saved settings, the person and the day', (
    tester,
  ) async {
    await openSettings(tester);
    expect(find.text('My rhythm'), findsOneWidget);
    expect(find.text('3 h'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is FacePainter,
      ),
      findsOneWidget,
      reason: 'the account face on the person button',
    );
    expect(isOn(tester, 'Nudges'), isTrue);
    await tester.scrollUntilVisible(find.text('New day starts at'), 200);
    expect(find.text('5:00 am'), findsOneWidget);
    expect(find.text('9 pm'), findsOneWidget);
  });

  testWidgets('a change shows at once and is saved', (tester) async {
    await openSettings(tester);
    await tester.tap(pressLabelled('More: Nudge me after'));
    await tester.pumpAndSettle();
    expect(find.text('4 h'), findsOneWidget);
    expect(
      server.bodyOf('/api/alerts'),
      containsPair('nudgeAfterMinutes', 240),
    );
    expect(
      server.bodyOf('/api/alerts'),
      containsPair('softReminderMinutes', 300),
    );

    await tester.tap(toggle('Nudges'));
    await tester.pumpAndSettle();
    expect(isOn(tester, 'Nudges'), isFalse);
    expect(isOn(tester, 'Notifications'), isFalse);
    expect(find.text('Nudge me after'), findsNothing);
    expect(server.bodyOf('/api/alerts'), containsPair('nudgesOn', false));
  });

  testWidgets('a failed save goes back and says so', (tester) async {
    server.routes['/api/alerts'] = (500, {'error': 'boom'});
    await openSettings(tester);
    await tester.tap(toggle('Nudges'));
    await tester.pumpAndSettle();
    expect(isOn(tester, 'Nudges'), isTrue);
    expect(find.text(couldNotSave), findsOneWidget);
  });

  /// Back in the app after Android's permission step.
  Future<void> comeBack(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('off a phone there is no permission step', (tester) async {
    await openSettings(tester);
    expect(find.text('Grant permission'), findsNothing);
  });

  testWidgets(
    'each missing permission gets its own line, and its button asks for that one only',
    (tester) async {
      phone.allowed = {'notifications', 'exact'};
      await openSettings(tester);
      expect(isOn(tester, 'Alarms'), isTrue);
      final overlay = find.text(grantText(PhonePermission.overlay));
      final fullscreen = find.text(grantText(PhonePermission.fullscreen));
      await tester.scrollUntilVisible(fullscreen, 200);
      expect(overlay, findsOneWidget);
      expect(pressLabelled('Grant permission'), findsNWidgets(2));

      await tester.tap(pressLabelled('Grant permission').last);
      await tester.pumpAndSettle();
      expect(phone.asked, [PhonePermission.fullscreen]);

      phone.allowed = {'notifications', 'fullscreen', 'exact'};
      await comeBack(tester);
      expect(fullscreen, findsNothing);
      expect(overlay, findsOneWidget);

      await tester.ensureVisible(pressLabelled('Grant permission'));
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Grant permission'));
      await tester.pumpAndSettle();
      expect(phone.asked, [
        PhonePermission.fullscreen,
        PhonePermission.overlay,
      ]);
      phone.allowed = {'notifications', 'overlay', 'fullscreen', 'exact'};
      await comeBack(tester);
      expect(overlay, findsNothing);
      expect(pressLabelled('Grant permission'), findsNothing);
    },
  );

  testWidgets(
    'turning a channel on asks Android first, and turns on once Android says yes',
    (tester) async {
      server.routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': {
          'nudgesOn': true,
          'alarms': {'on': false},
        },
      };
      phone.allowed = {'notifications', 'exact'};
      await openSettings(tester);
      await tester.scrollUntilVisible(toggle('Alarms'), 200);
      expect(isOn(tester, 'Alarms'), isFalse);

      await tester.tap(toggle('Alarms'));
      await tester.pumpAndSettle();
      expect(phone.asked, [PhonePermission.overlay]);
      expect(
        isOn(tester, 'Alarms'),
        isFalse,
        reason: 'Android hasn’t said yes',
      );
      expect(
        server.requests.where((r) => r.url.path == '/api/alerts'),
        isEmpty,
      );

      // Android said no: nothing changes.
      await comeBack(tester);
      expect(isOn(tester, 'Alarms'), isFalse);
      expect(
        server.requests.where((r) => r.url.path == '/api/alerts'),
        isEmpty,
      );

      // Android said yes to Display over other apps: Alarms turns on, and Full screen alerts
      // shows as its own line.
      await tester.tap(toggle('Alarms'));
      await tester.pumpAndSettle();
      phone.allowed = {'notifications', 'overlay', 'exact'};
      await comeBack(tester);
      expect(isOn(tester, 'Alarms'), isTrue);
      expect(server.bodyOf('/api/alerts')['alarms'], containsPair('on', true));
      expect(find.text(grantText(PhonePermission.fullscreen)), findsOneWidget);
    },
  );

  testWidgets('back returns to Today', (tester) async {
    await openSettings(tester);
    await tester.tap(pressLabelled('Back to Today'));
    await tester.pumpAndSettle();
    expect(find.text('My rhythm'), findsNothing);
    expect(find.text('MONDAY, DEC 14'), findsOneWidget);
  });

  /// Sign-in is checked at a wider view: the test font draws every letter 1 em wide, so its
  /// Google button would not fit 400 px.
  void widen(WidgetTester tester) =>
      tester.view.physicalSize = const Size(800, 860);

  Future<void> openAccount(WidgetTester tester) async {
    await openSettings(tester);
    await tester.tap(pressLabelled('Account'));
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsOneWidget);
  }

  testWidgets('Account exports to Downloads and opens Privacy', (tester) async {
    await openAccount(tester);
    expect(find.text('Sam'), findsOneWidget);
    await tester.tap(pressLabelled('Export my data'));
    await tester.pumpAndSettle();
    expect(saved, [('ankr-export-2026-12-14.zip', 'application/zip', 4)]);
    expect(
      find.text('Saved ankr-export-2026-12-14.zip to Downloads.'),
      findsOneWidget,
    );
    await tester.tap(pressLabelled('Privacy'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://ankr.test/privacy')]);
  });

  testWidgets('off a phone the sheet has no Developer section', (tester) async {
    await openAccount(tester);
    expect(find.text('DEVELOPER'), findsNothing);
    expect(find.text('Signing out keeps your entries.'), findsOneWidget);
  });

  testWidgets('in the app, Developer rings a test nudge and opens the log', (
    tester,
  ) async {
    phone
      ..allowed = {'notifications', 'overlay', 'fullscreen', 'exact'}
      ..appVersion = 'v1.0.0 (24)';
    await openAccount(tester);
    await tester.scrollUntilVisible(
      find.text('Developer log'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(AccountSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('v1.0.0 (24)'), findsOneWidget);
    await tester.tap(pressLabelled('Test nudge'));
    await tester.pumpAndSettle();
    expect(phone.testNudges, 1);
    expect(find.text(testNudgeSet), findsOneWidget);
    await tester.tap(pressLabelled('Developer log'));
    await tester.pumpAndSettle();
    expect(phone.devLogs, 1);
  });

  testWidgets('a failed export says so', (tester) async {
    server.routes['/api/account/export'] = (500, {'error': 'boom'});
    await openAccount(tester);
    await tester.tap(pressLabelled('Export my data'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(find.text(notExported), findsOneWidget);
  });

  testWidgets('back closes the sheet, then leaves My rhythm', (tester) async {
    await openAccount(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsNothing);
    expect(find.text('My rhythm'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('My rhythm'), findsNothing);
  });

  testWidgets('a drag down closes the sheet; a short one springs back', (
    tester,
  ) async {
    await openAccount(tester);
    await tester.timedDrag(
      find.text('Account'),
      const Offset(0, 60),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsOneWidget);
    await tester.timedDrag(
      find.text('Account'),
      const Offset(0, 200),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(find.text('Signed in with Google'), findsNothing);
  });

  testWidgets('Sign out goes back to sign-in', (tester) async {
    await openAccount(tester);
    widen(tester);
    await tester.tap(pressLabelled('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(
      server.requests.map((r) => r.url.path),
      contains('/api/auth/sign-out'),
    );
  });

  Future<void> holdToDelete(WidgetTester tester) async {
    final button = find.text('Delete account').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Are you sure?').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Are you really sure?').first);
    await tester.pumpAndSettle();
    final hold = await tester.startGesture(
      tester.getCenter(find.text('Hold for 5 seconds to delete').first),
    );
    await tester.pump(); // The fill's first frame: its clock starts here.
    await tester.pump(const Duration(seconds: 2));
    expect(
      server.requests.where((r) => r.method == 'DELETE'),
      isEmpty,
      reason: 'not yet held long enough',
    );
    await tester.pump(const Duration(seconds: 3, milliseconds: 100));
    await hold.up();
    await tester.pumpAndSettle();
  }

  testWidgets('Delete account asks three times, then deletes after the hold', (
    tester,
  ) async {
    await openAccount(tester);
    widen(tester);
    final button = find.text('Delete account').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Keep my account'), findsOneWidget);
    await tester.tap(pressLabelled('Keep my account'));
    await tester.pumpAndSettle();
    expect(find.text('Delete account'), findsWidgets);

    await holdToDelete(tester);
    expect(
      server.requests.where((r) => r.method == 'DELETE').map((r) => r.url.path),
      ['/api/account'],
    );
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(services.outbox.items, isEmpty);
  });

  testWidgets('a failed delete stays signed in and says so', (tester) async {
    server.routes['DELETE /api/account'] = (500, {'error': 'boom'});
    await openAccount(tester);
    await holdToDelete(tester);
    expect(find.text(notDeleted), findsOneWidget);
    expect(find.text('Hold for 5 seconds to delete'), findsWidgets);
  });

  group('Wake up and Commitments (ADR 0031)', () {
    setUp(() => server.routes['/api/routines'] = defaultRoutines.toJson());

    /// Brings [text] to the middle of the page (the header covers the top).
    Future<void> show(WidgetTester tester, String text) async {
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last,
      );
      await tester.runAsync(
        () => Scrollable.ensureVisible(
          tester.element(find.text(text)),
          alignment: 0.5,
        ),
      );
      await tester.pumpAndSettle();
    }

    Routines? saved() => services.outbox.latestRoutines;

    testWidgets('Test alarm rings the commitment in 10 seconds, as a test', (
      tester,
    ) async {
      await openSettings(tester);
      await show(tester, 'Test alarm');
      await tester.tap(pressLabelled('Test the Gym alarm'));
      await tester.pumpAndSettle();
      final alarm = phone.testCommitments.single;
      expect(alarm['id'], 'gym');
      expect(alarm['test'], true);
      expect(find.text(testCommitmentSet('Gym')), findsOneWidget);
      // Nothing saved: a test doesn't change the routines.
      expect(saved(), isNull);
    });

    testWidgets(
      'each kind of alarm shows its sound, and a tap opens the list',
      (tester) async {
        phone.soundNames = {
          AlarmSoundKind.wake: 'Sunrise',
          AlarmSoundKind.commitment: 'Bell',
          AlarmSoundKind.food: 'Phone’s alarm sound',
        };
        await openSettings(tester);
        await show(tester, 'Alarm sound');
        expect(find.text('Bell'), findsOneWidget);
        await tester.tap(pressLabelled('Alarm sound, Bell. Change'));
        await tester.pumpAndSettle();
        expect(phone.picked, [AlarmSoundKind.commitment]);
        await show(tester, 'Phone’s alarm sound');
        await tester.tap(pressLabelled('Sound, Phone’s alarm sound. Change'));
        await tester.pumpAndSettle();
        expect(phone.picked.last, AlarmSoundKind.food);
      },
    );

    testWidgets('a day chip saves on the phone at once', (tester) async {
      await openSettings(tester);
      await show(tester, 'GET READY');
      await tester.tap(pressLabelled('Gym on Wednesday'));
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.days, 1 << 2);
    });

    testWidgets('a task\'s minutes move the ring time live', (tester) async {
      await openSettings(tester);
      await show(tester, 'Alarm rings at');
      expect(find.text('8:00 am'), findsOneWidget);
      await show(tester, '~10 min');
      await tester.tap(pressLabelled('More: Head out to the gym'));
      await tester.pumpAndSettle();
      await show(tester, 'Alarm rings at');
      expect(find.text('7:59 am'), findsOneWidget);
      expect(find.text('26 min of tasks + 5 min buffer'), findsOneWidget);
    });

    testWidgets('× removes a task and Undo puts it back', (tester) async {
      await openSettings(tester);
      await show(tester, 'Fill my water bottle');
      await tester.tap(pressLabelled('Remove Fill my water bottle'));
      await tester.pumpAndSettle();
      expect(find.text('Removed “Fill my water bottle”.'), findsOneWidget);
      expect(
        saved()?.commitments.single.tasks.map((t) => t.id),
        isNot(contains('water')),
      );
      await tester.tap(pressLabelled('Undo'));
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.tasks[2].id, 'water');
      expect(find.textContaining('Removed'), findsNothing);
    });

    testWidgets('a task drags by its handle to a new place', (tester) async {
      await openSettings(tester);
      await show(tester, 'Pack my gym bag');
      final handle = find.bySemanticsLabel('Reorder Pack my gym bag');
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      // Up two rows and a bit: above "Put on gym clothes".
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.tasks.map((t) => t.id), [
        'teeth',
        'bag',
        'clothes',
        'water',
        'out',
      ]);
    });

    testWidgets('the wake alarm turns on and shows its time and days', (
      tester,
    ) async {
      await openSettings(tester);
      expect(find.text('7:45 am'), findsNothing, reason: 'off by default');
      await tester.tap(toggle('Wake alarm'));
      await tester.pumpAndSettle();
      expect(saved()?.wake.on, isTrue);
      expect(find.text('7:45 am'), findsOneWidget);
      expect(
        server.requests.where((r) => r.url.path == '/api/routines'),
        isNotEmpty,
      );
    });
  });
}
