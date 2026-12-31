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
import 'package:ankr/data/log_edits.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/main.dart';
import 'package:ankr/screens/settings/settings_page.dart';
import 'package:ankr/screens/settings/task_sheet.dart';
import 'package:ankr/ui/account_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:ankr/ui/person_button.dart';
import 'package:ankr/ui/press.dart';
import 'package:ankr/ui/name_field.dart';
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
  late FakePhoneUpdates updates;

  setUp(() {
    updates = FakePhoneUpdates();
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
      ..routes['/api/days/$monday'] = mondayAnswer()
      ..routes['/api/routines'] = defaultRoutines.toJson();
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
      phoneUpdates: updates,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
  }

  /// A stop on the day's timeline, by the start of its label ("every 3 h, Food nudges").
  Finder stop(String start) => find.byWidgetPredicate(
    (w) => w is Press && (w.label?.startsWith(start) ?? false),
  );

  /// Opens the Food nudges page from the timeline.
  Future<void> openFood(WidgetTester tester) async {
    await tester.ensureVisible(stop('every 3h, Food nudges'));
    await tester.pumpAndSettle();
    await tester.tap(stop('every 3h, Food nudges'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the day as a timeline, the person and the pause', (
    tester,
  ) async {
    await openSettings(tester);
    expect(find.text('My rhythm'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is FacePainter,
      ),
      findsOneWidget,
      reason: 'the account face on the person button',
    );
    // Monday, 14 December: no wake alarm set yet, the food stops, bed at 9 pm.
    expect(find.text('MONDAY, DEC 14'), findsOneWidget);
    expect(find.text('No wake alarm this day'), findsOneWidget);
    expect(find.text('First meal'), findsOneWidget);
    expect(find.text('every 3h'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Pause all alerts'), 200);
    expect(find.text('9 pm'), findsOneWidget);
    expect(find.text('12 am'), findsOneWidget);
  });

  testWidgets('a change on Food nudges shows at once and is saved', (
    tester,
  ) async {
    await openSettings(tester);
    await openFood(tester);
    expect(find.text('Food nudges'), findsWidgets);
    expect(find.text('3 h'), findsOneWidget);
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

    await tester.tap(toggle('Food nudges'));
    await tester.pumpAndSettle();
    expect(isOn(tester, 'Food nudges'), isFalse);
    expect(find.text('Nudge me after'), findsNothing);
    expect(find.text('How it reaches you'.toUpperCase()), findsNothing);
    expect(server.bodyOf('/api/alerts'), containsPair('nudgesOn', false));
  });

  testWidgets('Food nudges as a notification: alarms off, the bar on', (
    tester,
  ) async {
    await openSettings(tester);
    await openFood(tester);
    await tester.scrollUntilVisible(pressLabelled('Notification'), 200);
    await tester.tap(pressLabelled('Notification'));
    await tester.pumpAndSettle();
    final body = server.bodyOf('/api/alerts');
    expect(body['alarms'], containsPair('on', false));
    expect(body['notifications'], containsPair('bar', true));
    expect(body['notifications'], containsPair('popup', false));
    expect(find.text('Keep it pinned'), findsOneWidget);

    await tester.tap(pressLabelled('Quiet'));
    await tester.pumpAndSettle();
    final quiet = server.bodyOf('/api/alerts');
    expect(quiet['nudgesOn'], true, reason: 'quiet still shows on Today');
    expect(quiet['notifications'], containsPair('bar', false));
    expect(find.text('Vibrate'), findsNothing);
  });

  testWidgets('a failed save goes back and says so', (tester) async {
    server.routes['/api/alerts'] = (500, {'error': 'boom'});
    await openSettings(tester);
    await openFood(tester);
    await tester.tap(toggle('Food nudges'));
    await tester.pumpAndSettle();
    expect(isOn(tester, 'Food nudges'), isTrue);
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
    await openFood(tester);
    expect(find.text('Grant permission'), findsNothing);
  });

  testWidgets(
    'each missing permission gets its own line, and its button asks for that one only',
    (tester) async {
      phone.allowed = {'notifications', 'exact'};
      await openSettings(tester);
      await openFood(tester);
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

  testWidgets('missing permissions show on the main page, one Grant each', (
    tester,
  ) async {
    phone.allowed = {'exact'};
    await openSettings(tester);
    expect(find.text('ANDROID NEEDS'), findsOneWidget);
    expect(pressLabelled('Grant permission'), findsNWidgets(2));
    // Food nudges ring as alarms by default: the banner and the full screen.
    await tester.tap(pressLabelled('Grant permission').first);
    await tester.pumpAndSettle();
    expect(phone.asked, [PhonePermission.overlay]);
    phone.allowed = {'exact', 'overlay', 'fullscreen'};
    await comeBack(tester);
    expect(find.text('ANDROID NEEDS'), findsNothing);
  });

  testWidgets(
    'picking Alarm asks Android first, and takes effect once Android says yes',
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
      await openFood(tester);
      await tester.scrollUntilVisible(pressLabelled('Alarm'), 200);

      await tester.tap(pressLabelled('Alarm'));
      await tester.pumpAndSettle();
      expect(phone.asked, [PhonePermission.overlay]);
      expect(find.text('Keep it pinned'), findsOneWidget, reason: 'not yet');
      expect(
        server.requests.where((r) => r.url.path == '/api/alerts'),
        isEmpty,
      );

      // Android said no: nothing changes.
      await comeBack(tester);
      expect(
        server.requests.where((r) => r.url.path == '/api/alerts'),
        isEmpty,
      );

      // Android said yes to Display over other apps: Alarm takes effect, and Full screen alerts
      // shows as its own line.
      await tester.tap(pressLabelled('Alarm'));
      await tester.pumpAndSettle();
      phone.allowed = {'notifications', 'overlay', 'exact'};
      await comeBack(tester);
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
      ..appVersion = 'v0.30.139';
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
    expect(find.text('v0.30.139'), findsOneWidget);
    await tester.tap(pressLabelled('Test nudge'));
    await tester.pumpAndSettle();
    expect(phone.testNudges, 1);
    expect(find.text(testNudgeSet), findsOneWidget);
    await tester.tap(pressLabelled('Developer log'));
    await tester.pumpAndSettle();
    expect(phone.devLogs, 1);
  });

  testWidgets('Developer checks for updates, then offers the one found', (
    tester,
  ) async {
    phone.appVersion = 'v0.30.139';
    updates.build = 139;
    server.routes[releasesPath] = [release(139)];
    await openAccount(tester);
    expect(find.text('Up to date'), findsOneWidget);
    server.routes[releasesPath] = [release(140), release(139)];
    await tester.tap(pressLabelled('Check for updates'));
    await tester.pumpAndSettle();
    expect(pressLabelled('Download update'), findsOneWidget);
    expect(find.text('v0.30.140'), findsOneWidget);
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

  group('Wake up and Commitments (ADR 0031, 0032)', () {
    // The gym on Monday, Wednesday and Friday, so Monday's timeline shows it.
    setUp(
      () => server.routes['/api/routines'] = defaultRoutines
          .copyWith(
            commitments: [
              defaultRoutines.commitments.single.copyWith(days: 0x15),
            ],
          )
          .toJson(),
    );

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

    Future<void> openGym(WidgetTester tester) async {
      await openSettings(tester);
      await tester.tap(stop('8:30 am, Gym'));
      await tester.pumpAndSettle();
    }

    Future<void> openWake(WidgetTester tester) async {
      await openSettings(tester);
      await tester.tap(stop('—, Wake up'));
      await tester.pumpAndSettle();
    }

    testWidgets('the gym shows on its days with its get ready, and opens', (
      tester,
    ) async {
      await openSettings(tester);
      expect(
        stop('7:55 am, Getting ready, 2 steps, and 3 just for Gym'),
        findsOneWidget,
      );
      expect(find.text('Gym'), findsOneWidget);
      // Tuesday: no gym, listed below the day.
      await tester.tap(pressLabelled('Tuesday, no wake alarm'));
      await tester.pumpAndSettle();
      expect(find.text('TUESDAY, DEC 15'), findsOneWidget);
      expect(find.text('NOT ON TUESDAYS'), findsOneWidget);
      await tester.tap(pressLabelled('Gym, Mon, Wed, Fri. Open'));
      await tester.pumpAndSettle();
      expect(find.text('GET READY'), findsOneWidget);
      await tester.tap(pressLabelled('Back to My rhythm'));
      await tester.pumpAndSettle();
      expect(find.text('TUESDAY, DEC 15'), findsOneWidget);
    });

    testWidgets('Test alarm rings the commitment in 10 seconds, as a test', (
      tester,
    ) async {
      await openGym(tester);
      await tester.ensureVisible(pressLabelled('Test the Gym alarm'));
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Test the Gym alarm'));
      await tester.pumpAndSettle();
      final alarm = phone.testCommitments.single;
      expect(alarm['id'], 'gym');
      expect(alarm['test'], true);
      expect(find.text(testCommitmentSet('Gym')), findsOneWidget);
      // Nothing saved: a test doesn't change the routines.
      expect(saved(), isNull);
    });

    testWidgets('each stop shows its own sound, and a tap opens the list', (
      tester,
    ) async {
      phone.soundNames = {
        AlarmSoundKind.wake: 'Sunrise',
        AlarmSoundKind.commitment: 'Bell',
        AlarmSoundKind.food: 'Phone’s alarm sound',
      };
      await openGym(tester);
      await show(tester, 'Bell');
      await tester.tap(pressLabelled('Sound, Bell. Change'));
      await tester.pumpAndSettle();
      expect(phone.picked, [AlarmSoundKind.commitment]);
      await tester.tap(pressLabelled('Back to My rhythm'));
      await tester.pumpAndSettle();
      await openFood(tester);
      await show(tester, 'Phone’s alarm sound');
      await tester.tap(pressLabelled('Sound, Phone’s alarm sound. Change'));
      await tester.pumpAndSettle();
      expect(phone.picked.last, AlarmSoundKind.food);
    });

    testWidgets('a commitment picks its style and vibration', (tester) async {
      await openGym(tester);
      await show(tester, 'HOW IT REACHES YOU');
      await tester.tap(pressLabelled('Notification'));
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.style, AlertStyle.notification);
      await tester.tap(toggle('Vibrate'));
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.vibrate, isFalse);
      await tester.tap(pressLabelled('Quiet'));
      await tester.pumpAndSettle();
      expect(find.text('Vibrate'), findsNothing);
    });

    testWidgets('a day chip saves on the phone at once', (tester) async {
      await openGym(tester);
      await tester.tap(pressLabelled('Gym on Tuesday'));
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.days, 0x17);
    });

    Finder taskRow(String name) => find.byWidgetPredicate(
      (w) => w is Press && (w.label?.startsWith('$name, about ') ?? false),
    );

    Future<void> openTask(WidgetTester tester, String name) async {
      await tester.ensureVisible(taskRow(name));
      await tester.pumpAndSettle();
      await tester.tap(taskRow(name));
      await tester.pumpAndSettle();
    }

    final adding = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Add something small',
    );

    Future<void> addItem(WidgetTester tester, String item) async {
      await tester.enterText(adding, item);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    List<String>? lastItems() => saved()?.commitments.single.tasks.last.items;

    testWidgets('a task opens its sheet, and its minutes move the ring time', (
      tester,
    ) async {
      await openGym(tester);
      await show(tester, 'Alarm rings at');
      expect(find.text('7:55 am'), findsOneWidget);
      await openTask(tester, 'Head out to the gym');
      await tester.tap(pressLabelled('More: Takes about'));
      await tester.pumpAndSettle();
      expect(find.text('11 min'), findsOneWidget);
      await tester.tap(pressLabelled('Close Head out to the gym'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskSheet), findsNothing);
      await show(tester, 'Alarm rings at');
      expect(find.text('7:54 am'), findsOneWidget);
      expect(find.text('31 min of tasks + 5 min buffer'), findsOneWidget);
    });

    testWidgets('Mental preparation is first for good: only its minutes and '
        'small items change (ADR 0054)', (tester) async {
      await openGym(tester);
      await show(tester, 'Mental preparation');
      expect(find.bySemanticsLabel('Reorder Mental preparation'), findsNothing);
      await openTask(tester, 'Mental preparation');
      expect(find.text('Delete this task'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(TaskSheet),
          matching: find.byType(NameField),
        ),
        findsNothing,
      );
      await tester.tap(pressLabelled('More: Takes about'));
      await tester.pumpAndSettle();
      final first = saved()!.commitments.single.tasks.first;
      expect((first.id, first.minutes), (prepId, 6));
    });

    testWidgets('Delete this task takes two taps and closes the sheet, and '
        'Undo puts it back', (tester) async {
      await openGym(tester);
      await openTask(tester, 'Fill my water bottle');
      await tester.tap(find.text('Delete this task'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskSheet), findsOneWidget);
      await tester.tap(find.text('Tap again to delete'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskSheet), findsNothing);
      expect(find.text('Fill my water bottle deleted'), findsOneWidget);
      expect(
        saved()?.commitments.single.tasks.map((t) => t.id),
        isNot(contains('water')),
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.tasks[3].id, 'water');
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('small items are added one after another, and taken off', (
      tester,
    ) async {
      await openGym(tester);
      await openTask(tester, 'Head out to the gym');
      await addItem(tester, 'Protein bar');
      // The keyboard stays up for the next one.
      expect(tester.testTextInput.isVisible, isTrue);
      await addItem(tester, 'Headphones');
      expect(lastItems(), ['Protein bar', 'Headphones']);
      // Delete shows only beside the one being edited.
      expect(find.text('Delete'), findsNothing);
      await tester.tap(find.text('Protein bar'));
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Delete Protein bar'));
      await tester.pumpAndSettle();
      expect(lastItems(), ['Protein bar', 'Headphones']);
      await tester.tap(find.text('Tap again'));
      await tester.pumpAndSettle();
      expect(lastItems(), ['Headphones']);
      expect(find.text('Protein bar deleted'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(lastItems(), ['Protein bar', 'Headphones']);
      // What was typed over it goes with it, not into the one that takes its place.
      await tester.enterText(
        find.widgetWithText(TextField, 'Protein bar'),
        'Bar',
      );
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Delete Protein bar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tap again'));
      await tester.pumpAndSettle();
      expect(lastItems(), ['Headphones']);
      await tester.pump(LogEdits.undoFor);
      await tester.tap(pressLabelled('Close Head out to the gym'));
      await tester.pumpAndSettle();
      expect(find.text('Headphones'), findsOneWidget);
    });

    testWidgets('closing the sheet keeps what was being typed', (tester) async {
      await openGym(tester);
      await openTask(tester, 'Head out to the gym');
      await tester.enterText(adding, 'Keys');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byType(TaskSheet), findsNothing);
      expect(lastItems(), ['Keys']);
    });

    testWidgets('a small item drags to a new place without moving the sheet', (
      tester,
    ) async {
      await openGym(tester);
      await openTask(tester, 'Head out to the gym');
      await addItem(tester, 'Protein bar');
      await addItem(tester, 'Headphones');
      await addItem(tester, 'Lock');
      final gesture = await tester.startGesture(
        tester.getCenter(find.bySemanticsLabel('Reorder Protein bar')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 7; i++) {
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(TaskSheet), findsOneWidget);
      expect(lastItems(), ['Headphones', 'Lock', 'Protein bar']);
    });

    testWidgets('+ Add a task opens the new task, its name ready to type', (
      tester,
    ) async {
      await openGym(tester);
      await tester.ensureVisible(pressLabelled('Add a task to Gym'));
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Add a task to Gym'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskSheet), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      tester.testTextInput.enterText('Find my keys');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.tasks.last.name, 'Find my keys');
    });

    testWidgets('Getting ready is there from the start, used by the gym; once '
        'deleted, its steps stay and it does not come back', (tester) async {
      await openSettings(tester);
      await show(tester, 'ROUTINES');
      expect(find.text('2 steps · 8 min. Used by Gym'), findsOneWidget);
      // Once on the timeline, once under Routines.
      expect(find.text('Getting ready'), findsNWidgets(2));
      await tester.tap(find.text('Getting ready').last);
      await tester.pumpAndSettle();
      expect(find.text('Put on clothes'), findsOneWidget);
      expect(find.text('rings 7:55 am'), findsOneWidget);
      await show(tester, 'Delete getting ready');
      await tester.tap(find.text('Delete getting ready'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Tap again'));
      await tester.pumpAndSettle();
      await tester.pump(LogEdits.undoFor);
      final kept = routinesFrom(saved()!.toJson());
      expect(kept.shared, isEmpty);
      expect(kept.commitments.single.tasks.map((t) => t.name), [
        'Mental preparation',
        'Brush my teeth',
        'Put on gym clothes',
        'Fill my water bottle',
        'Pack my gym bag',
        'Head out to the gym',
      ]);
    });

    testWidgets('a routine made from the gym changes it from its own page', (
      tester,
    ) async {
      final own = ownTasksOnly;
      server.routes['/api/routines'] = own
          .copyWith(commitments: [own.commitments.single.copyWith(days: 0x15)])
          .toJson();
      Future<void> tap(String label) async {
        await tester.ensureVisible(pressLabelled(label));
        await tester.pumpAndSettle();
        await tester.tap(pressLabelled(label));
        await tester.pumpAndSettle();
      }

      await openGym(tester);
      await tap('Add a routine to Gym');
      await tap('Brush my teeth, ~3 min');
      await tap('Put on gym clothes, ~5 min');
      await tap('Make this routine');
      expect(saved()?.shared.single.name, 'Getting ready');
      expect(saved()?.shared.single.tasks.map((t) => t.id), [
        'teeth',
        'clothes',
      ]);
      await tap('Close Add a routine');
      expect(find.text('From Getting ready'), findsOneWidget);

      // Changed just for the gym, then everywhere.
      await openTask(tester, 'Put on gym clothes');
      expect(find.textContaining('just for Gym'), findsOneWidget);
      await tap('More: Takes about');
      expect(saved()?.commitments.single.tasks[2].minutes, 6);
      expect(saved()?.shared.single.tasks[1].minutes, 5);
      await tap('Use the usual one');
      expect(saved()?.commitments.single.tasks[2].minutes, 5);
      await tap('Change it everywhere');
      expect(find.text('USED BY'), findsOneWidget);
      expect(find.text('rings 7:55 am'), findsOneWidget);
      await openTask(tester, 'Brush my teeth');
      await tap('More: Takes about');
      await tap('Close Brush my teeth');
      expect(find.text('rings 7:54 am'), findsOneWidget);
      expect(saved()?.commitments.single.tasks[1].minutes, 4);

      await tap('Back to My rhythm');
      await show(tester, 'ROUTINES');
      expect(find.text('2 steps · 9 min. Used by Gym'), findsOneWidget);
    });

    testWidgets('a routine turned off for a plan comes back with Undo', (
      tester,
    ) async {
      await openGym(tester);
      await tester.tap(pressLabelled('Back to My rhythm'));
      await tester.pumpAndSettle();
      await show(tester, '+ New routine');
      await tester.tap(pressLabelled('New routine'));
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Add a step to New routine'));
      await tester.pumpAndSettle();
      tester.testTextInput.enterText('Rinse my face');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Close Rinse my face'));
      await tester.pumpAndSettle();
      await tester.tap(pressLabelled('Back to My rhythm'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(stop('8:30 am, Gym'));
      await tester.pumpAndSettle();
      await tester.tap(stop('8:30 am, Gym'));
      await tester.pumpAndSettle();
      Future<void> toggle() async {
        await tester.ensureVisible(pressLabelled('Add a routine to Gym'));
        await tester.pumpAndSettle();
        await tester.tap(pressLabelled('Add a routine to Gym'));
        await tester.pumpAndSettle();
        await tester.tap(pressLabelled('New routine, 1 step · 5 min'));
        await tester.pumpAndSettle();
        await tester.tap(pressLabelled('Close Add a routine'));
        await tester.pumpAndSettle();
      }

      List<String> names() => [
        for (final t in saved()!.commitments.single.tasks) t.name,
      ];
      await toggle();
      expect(names()[1], 'Rinse my face');
      await toggle();
      expect(names(), isNot(contains('Rinse my face')));
      expect(find.text('New routine left out of gym'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(names()[1], 'Rinse my face');
    });

    testWidgets('a task drags by its handle to a new place', (tester) async {
      await openGym(tester);
      await show(tester, 'Pack my gym bag');
      final handle = find.bySemanticsLabel('Reorder Pack my gym bag');
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      // Up two rows and a bit : above "Put on gym clothes".
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.tasks.map((t) => t.id), [
        'prep',
        'teeth',
        'bag',
        'clothes',
        'water',
        'out',
      ]);
    });

    testWidgets('Delete takes two taps, then the commitment is gone until '
        'Undo, which the next change ends', (tester) async {
      await openGym(tester);
      await show(tester, 'Delete gym');
      await tester.tap(find.text('Delete gym'));
      await tester.pumpAndSettle();
      expect(saved(), isNull);
      Future<void> again() async {
        await tester.tap(find.text('Tap again to delete'));
        await tester.pumpAndSettle();
        expect(saved()?.commitments, isEmpty);
        expect(find.text('MONDAY, DEC 14'), findsOneWidget);
      }

      await again();
      // From Today too: the page that deleted it is gone by then.
      await tester.tap(pressLabelled('Back to Today'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(saved()?.commitments.single.name, 'Gym');

      await tester.tap(pressLabelled('My rhythm settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(stop('8:30 am, Gym'));
      await tester.pumpAndSettle();
      await tester.tap(stop('8:30 am, Gym'));
      await tester.pumpAndSettle();
      await show(tester, 'Delete gym');
      await tester.tap(find.text('Delete gym'));
      await tester.pumpAndSettle();
      await again();
      final add = pressLabelled('Add a commitment to Monday');
      await Scrollable.ensureVisible(tester.element(add), alignment: 0.3);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set for every Monday'));
      await tester.pumpAndSettle();
      expect(find.text('Gym deleted'), findsNothing);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('+ Add to this day sets one up on that weekday, every week', (
      tester,
    ) async {
      await openSettings(tester);
      await tester.scrollUntilVisible(find.text('+ Add to this day'), 200);
      await tester.tap(pressLabelled('Add a commitment to Monday'));
      await tester.pumpAndSettle();
      expect(saved(), isNull, reason: 'nothing until it is set');
      await tester.enterText(find.byType(TextField).first, 'swim');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set for every Monday'));
      await tester.pumpAndSettle();
      final added = saved()!.commitments.last;
      expect((added.name, added.days, added.date), ('Swim', 1, null));
      expect(find.text('Swim'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('the wake alarm turns on, with its time on the strip', (
      tester,
    ) async {
      await openWake(tester);
      await tester.tap(toggle('Wake alarm'));
      await tester.pumpAndSettle();
      expect(saved()?.wake.on, isTrue);
      expect(find.text('7:45 am'), findsNWidgets(2), reason: 'Monday, usual');
      expect(
        server.requests.where((r) => r.url.path == '/api/routines'),
        isNotEmpty,
      );
      await tester.tap(pressLabelled('Notification'));
      await tester.pumpAndSettle();
      expect(saved()?.wake.style, AlertStyle.notification);
      await tester.tap(pressLabelled('Back to My rhythm'));
      await tester.pumpAndSettle();
      expect(
        pressLabelled('Monday, wake at 7:45, a commitment'),
        findsOneWidget,
      );
      expect(find.text('Notification'), findsOneWidget);
    });

    testWidgets('holding the gym skips the next one, with Undo (ADR 0049)', (
      tester,
    ) async {
      await openSettings(tester);
      await tester.tap(pressLabelled('Wednesday, no wake alarm, a commitment'));
      await tester.pumpAndSettle();
      await tester.longPress(stop('8:30 am, Gym'));
      await tester.pumpAndSettle();
      expect(find.text('As usual again on Wednesday, Dec 23.'), findsOneWidget);
      expect(saved(), isNull, reason: 'holding alone changes nothing');
      await tester.tap(find.text('Skip it'));
      await tester.pumpAndSettle();
      expect(saved()!.commitments.single.offDays, ['2026-12-16']);
      expect(stop('8:30 am, Gym, Skipped. Back Wed, Dec 23'), findsOneWidget);
      expect(stop('7:55 am, Getting ready'), findsNothing);
      expect(pressLabelled('Wednesday, no wake alarm'), findsOneWidget);

      expect(find.text('Gym skipped on Dec 16'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(saved()!.commitments.single.offDays, isEmpty);
      expect(stop('7:55 am, Getting ready'), findsOneWidget);
    });

    testWidgets('today’s gym is over, so its page skips next week’s, and '
        'brings it back', (tester) async {
      await openGym(tester);
      await show(tester, 'Skip or change Mon, Dec 21');
      await tester.tap(find.text('Skip or change Mon, Dec 21'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip it'));
      await tester.pumpAndSettle();
      expect(saved()!.commitments.single.offDays, ['2026-12-21']);
      await tester.tap(find.text('Change Mon, Dec 21'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bring it back'));
      await tester.pumpAndSettle();
      expect(saved()!.commitments.single.offDays, isEmpty);
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('holding the gym moves the next one, with Undo (ADR 0050)', (
      tester,
    ) async {
      await openSettings(tester);
      await tester.tap(pressLabelled('Wednesday, no wake alarm, a commitment'));
      await tester.pumpAndSettle();
      await tester.longPress(stop('8:30 am, Gym'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change the time'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.tap(pressLabelled('Later'));
        await tester.pump();
      }
      expect(find.text('Alarm rings at 8:25'), findsOneWidget);
      expect(saved(), isNull, reason: 'picking alone changes nothing');
      await tester.tap(find.text('Set for Wed, Dec 16'));
      await tester.pumpAndSettle();
      expect(saved()!.commitments.single.dayTimes, {'2026-12-16': 540});
      expect(stop('9 am, Gym, Usually 8:30'), findsOneWidget);
      expect(stop('8:25 am, Getting ready'), findsOneWidget);

      expect(find.text('Gym at 9:00 on Dec 16'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(saved()!.commitments.single.dayTimes, isEmpty);
      expect(stop('8:30 am, Gym'), findsOneWidget);
    });

    testWidgets('a food stop has nothing to skip', (tester) async {
      await openSettings(tester);
      await tester.longPress(stop('9:30 am, First meal'));
      await tester.pumpAndSettle();
      expect(find.text('Skip it'), findsNothing);
    });

    testWidgets('Pause all alerts saves on the phone at once', (tester) async {
      await openSettings(tester);
      await tester.scrollUntilVisible(toggle('Pause all alerts'), 200);
      await tester.tap(toggle('Pause all alerts'));
      await tester.pumpAndSettle();
      expect(saved()?.paused, isTrue);
      expect(find.text('Paused'), findsWidgets);
    });
  });
}
