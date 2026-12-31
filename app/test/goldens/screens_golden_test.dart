// Golden seam: every app screen state drawn with the real font, compared with the PNGs in
// test/goldens/screens/ (ADR 0029: golden tests replace the web gallery for app screens). The
// whole app runs, signed in, against a fake Worker and a fixed clock, with reduced motion so frames
// settle. Photos are left out (their bytes decode on a real thread, so they would land at random);
// cards show their plate placeholders instead.
//
// After a deliberate change to how a screen looks: `flutter test --update-goldens test/goldens`,
// look at the new PNGs, and commit them with the change.

import 'dart:async';

import 'package:ankr/add/camera.dart';
import 'package:ankr/data/log_edits.dart';
import 'package:ankr/alarms/phone_alarms.dart';
import 'package:ankr/alarms/phone_ready.dart';
import 'package:ankr/view/rhythm.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/credentials.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/routines.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/main.dart';
import 'package:ankr/screens/ready/ready_header.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ankr/ui/press.dart';
import 'package:ankr/update/apk_downloads.dart';
import 'package:ankr/update/phone_updates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;

import '../screens/eating_test.dart' show appointment;
import '../screens/add_page_test.dart' show FakeCamera;
import '../screens/today_page_test.dart'
    show MovingClock, at, monday, mondayAnswer, pressLabelled, zone;
import '../support/any_time_runs.dart';
import '../support/fakes.dart';

/// The page's own list: the last up-and-down scrollable (name fields scroll sideways).
final _page = find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .last;

const _all = {'notifications', 'overlay', 'fullscreen', 'exact'};

void main() {
  initTimeZones();

  setUpAll(() async {
    final loader = FontLoader('Hanken Grotesk');
    for (final weight in [500, 600, 700, 800]) {
      loader.addFont(rootBundle.load('assets/fonts/HankenGrotesk-$weight.ttf'));
    }
    await loader.load();
  });

  late FakeServer server;

  setUp(() {
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': {'nudgesOn': true},
      }
      ..routes['/api/account'] = {
        'email': 'sam@example.test',
        'name': 'Sam Rivers',
      }
      ..routes['/api/days/$monday'] = mondayAnswer()
      ..routes['/api/days'] = {
        'days': [mondayAnswer()],
      }
      // Wake at 7:45 on weekdays; the gym on Monday, Wednesday and Friday.
      ..routes['/api/routines'] = defaultRoutines
          .copyWith(
            wake: defaultRoutines.wake.copyWith(on: true, days: 0x1f),
            commitments: [
              defaultRoutines.commitments.single.copyWith(
                days: 0x15,
                // A small item under the last task (Didi, 2026-12-22).
                tasks: [
                  for (final t in defaultRoutines.commitments.single.tasks)
                    t.id == 'out'
                        ? t.copyWith(items: const ['Grab a protein bar'])
                        : t,
                ],
              ),
            ],
          )
          .toJson();
  });

  Future<void> open(
    WidgetTester tester, {
    String? token = 'kept',
    PhoneAlarms phone = const NoPhoneAlarms(),
    String? link,
    PhoneReady? ready,
    PhoneUpdates updates = const NoPhoneUpdates(),
    FetchApk? fetchApk,
    String now = '2026-12-14T14:22',
    AddCamera Function() newCamera = DeviceCamera.new,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final services = AppServices(
      client: server.client,
      baseUrl: Uri.parse('https://ankr.test'),
      // No passkey on the phone: signed out means the first-time sign-in.
      credentials: FakeCredentials()..passkey = CredentialProblem.none,
      tokens: MemoryTokenStore()..token = token,
      answers: MemoryAnswerStore(),
      zone: zone,
      clock: MovingClock(at(now)),
      takeLink: () async {
        final l = link;
        link = null;
        return l;
      },
      listenLinks: (_) {},
      phoneAlarms: phone,
      phoneReady: ready ?? FakePhoneReady(null),
      phoneUpdates: updates,
      fetchApk: fetchApk,
      newCamera: newCamera,
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
  }

  Future<void> expectScreen(WidgetTester tester, String name) =>
      expectLater(find.byType(AnkrApp), matchesGoldenFile('screens/$name.png'));

  Future<void> go(WidgetTester tester, String tab) async {
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == tab,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sign-in, first time', (tester) async {
    await open(tester, token: null);
    await expectScreen(tester, 'sign-in');
  });

  testWidgets('Today with two logs', (tester) async {
    await open(tester);
    await expectScreen(tester, 'today');
  });

  testWidgets('Today with an app update, offered and downloading', (
    tester,
  ) async {
    server.routes[releasesPath] = [release(140, bytes: 62718842)];
    final apk = Completer<String>();
    await open(
      tester,
      updates: FakePhoneUpdates(build: 139),
      fetchApk: (_, onProgress) {
        onProgress(0.42);
        return apk.future;
      },
    );
    await expectScreen(tester, 'today-update');
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'today-update-downloading');
  });

  testWidgets('Today while getting ready for the gym', (tester) async {
    // 8:08: up at 7:52, the gym checklist started at 8:01 with two tasks done, nothing eaten.
    server
      ..routes['/api/days/$monday'] = {
        'day': monday,
        'closed': null,
        'entries': <Object>[],
      }
      ..routes['/api/runs'] = {
        'from': monday,
        'to': monday,
        'runs': [
          {
            'id': 'w1',
            'day': monday,
            'updatedAt': at('2026-12-14T07:58'),
            'body': {
              'kind': 'wake',
              'rangAt': at('2026-12-14T07:45'),
              'snoozes': 1,
              'upAt': at('2026-12-14T07:52'),
              'stillUpAt': at('2026-12-14T07:57'),
              'rangAgain': false,
            },
          },
          {
            'id': 'r1',
            'day': monday,
            'updatedAt': at('2026-12-14T08:07'),
            'body': {
              'kind': 'commitment',
              'commitmentId': 'gym',
              'rangAt': at('2026-12-14T08:00'),
              'snoozedMinutes': 0,
              'startedAt': at('2026-12-14T08:01'),
              'arrivedAt': null,
              'skipped': false,
              'tasks': [
                for (final (id, name, minutes, done) in [
                  ('teeth', 'Brush my teeth', 3, '08:03'),
                  ('clothes', 'Put on gym clothes', 5, '08:07'),
                ])
                  {
                    'taskId': id,
                    'name': name,
                    'plannedMinutes': minutes,
                    'status': 'done',
                    'startedAt': null,
                    'at': at('2026-12-14T$done'),
                  },
              ],
            },
          },
        ],
      };
    await open(tester, now: '2026-12-14T08:08');
    await tester.tap(find.text('Get ready for gym'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'today-getting-ready');
  });

  testWidgets('Today with no signal and nothing kept', (tester) async {
    server.routes['/api/days/$monday'] = (503, {'error': 'down'});
    await open(tester);
    await expectScreen(tester, 'today-cannot-reach');
  });

  testWidgets('Today after Going to bed', (tester) async {
    server.routes['/api/days/$monday'] = mondayAnswer(
      closedAt: '2026-12-14T14:00',
    );
    await open(tester);
    await expectScreen(tester, 'today-closed');
  });

  testWidgets('Looking back: photos and trends', (tester) async {
    await open(tester);
    await go(tester, 'Days');
    await expectScreen(tester, 'days-photos');
    await tester.tap(find.text('Trends'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'days-trends');
  });

  testWidgets('A missed gym keeps Getting ready', (tester) async {
    server.routes['/api/runs'] = {
      'from': '2026-11-17',
      'to': monday,
      'runs': [
        {
          'id': 'r1',
          'day': monday,
          'updatedAt': at('2026-12-14T08:12'),
          'body': {
            'kind': 'commitment',
            'commitmentId': 'gym',
            'rangAt': at('2026-12-14T08:00'),
            'snoozedMinutes': 0,
            'startedAt': at('2026-12-14T08:01'),
            'arrivedAt': null,
            'skipped': true,
            'tasks': [
              for (final (id, done) in [
                ('teeth', '08:04'),
                ('clothes', '08:09'),
                ('water', '08:11'),
              ])
                {
                  'taskId': id,
                  'name': id,
                  'plannedMinutes': 3,
                  'status': 'done',
                  'startedAt': at('2026-12-14T08:01'),
                  'at': at('2026-12-14T$done'),
                },
            ],
          },
        },
      ],
    };
    await open(tester);
    await tester.tap(find.text('Getting ready'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'today-missed-gym');
    await go(tester, 'Days');
    await tester.tap(find.text('2/2'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'days-missed-gym');
  });

  testWidgets('Looking back: the gym on Week and Trends', (tester) async {
    // Monday on time with every task (opened), Friday late with one skipped.
    Map<String, Object?> gymRun(
      String id,
      String day,
      String arrived,
      List<(String, String, String, String)> tasks,
    ) => {
      'id': id,
      'day': day,
      'updatedAt': at('${day}T09:00'),
      'body': {
        'kind': 'commitment',
        'commitmentId': 'gym',
        'rangAt': at('${day}T08:00'),
        'snoozedMinutes': 0,
        'startedAt': at('${day}T08:01'),
        'arrivedAt': at('${day}T$arrived'),
        'skipped': false,
        'tasks': [
          for (final (taskId, status, from, to) in tasks)
            {
              'taskId': taskId,
              'name': taskId == prepId ? 'Mental preparation' : taskId,
              'plannedMinutes': defaultRoutines.commitments.single.tasks
                  .firstWhere((t) => t.id == taskId)
                  .minutes,
              'status': status,
              'startedAt': at('${day}T$from'),
              'at': at('${day}T$to'),
            },
        ],
      },
    };
    server.routes['/api/runs'] = {
      'from': '2026-11-17',
      'to': monday,
      'runs': [
        {
          'id': 'w1',
          'day': monday,
          'updatedAt': at('2026-12-14T07:58'),
          'body': {
            'kind': 'wake',
            'rangAt': at('2026-12-14T07:45'),
            'snoozes': 1,
            'upAt': at('2026-12-14T07:52'),
            'stillUpAt': null,
            'rangAgain': false,
          },
        },
        gymRun('r1', monday, '08:28', [
          (prepId, 'done', '07:55', '08:01'),
          ('teeth', 'done', '08:01', '08:04'),
          ('clothes', 'done', '08:04', '08:10'),
          ('water', 'done', '08:10', '08:12'),
          ('bag', 'done', '08:12', '08:20'),
          ('out', 'done', '08:20', '08:28'),
        ]),
        gymRun('r0', '2026-12-11', '08:36', [
          (prepId, 'done', '07:55', '08:01'),
          ('teeth', 'done', '08:01', '08:04'),
          ('clothes', 'done', '08:04', '08:11'),
          ('water', 'skipped', '08:11', '08:11'),
          ('bag', 'done', '08:11', '08:19'),
          ('out', 'done', '08:19', '08:36'),
        ]),
      ],
    };
    await open(tester);
    await go(tester, 'Days');
    await tester.tap(find.text('6/6'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'days-week-gym');
    await tester.tap(find.text('Trends'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'days-trends-gym');
  });

  testWidgets('Looking back: a log opens inside its day', (tester) async {
    await open(tester);
    await go(tester, 'Days');
    await tester.tap(pressLabelled('Lunch at 12:10'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'days-log-open');
  });

  testWidgets('My rhythm', (tester) async {
    await open(tester);
    // Tall enough for the whole page: the day, and the routines it is built from.
    tester.view.physicalSize = const Size(400, 1080);
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings');
  });

  testWidgets('My rhythm: changing just the next gym (ADR 0049, 0050)', (
    tester,
  ) async {
    await open(tester);
    tester.view.physicalSize = const Size(400, 1080);
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
    Finder starting(String label) => find.byWidgetPredicate(
      (w) => w is Press && (w.label?.startsWith(label) ?? false),
    );
    await tester.tap(starting('Wednesday'));
    await tester.pumpAndSettle();
    await tester.longPress(starting('8:30 am, Gym'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'next-sheet');
    await tester.tap(find.text('Skip it'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'next-skipped');
    await tester.longPress(starting('8:30 am, Gym'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change the time'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 18; i++) {
      await tester.tap(pressLabelled('Later'));
      await tester.pump();
    }
    await expectScreen(tester, 'next-time');
    await tester.tap(find.text('Set for Wed, Dec 16'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'next-moved');
    await tester.pump(const Duration(seconds: 8));
  });

  /// Opens one stop of Monday's timeline, by the start of its label.
  Future<void> openStop(WidgetTester tester, String start) async {
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
    final stop = find.byWidgetPredicate(
      (w) => w is Press && (w.label?.startsWith(start) ?? false),
    );
    await tester.ensureVisible(stop);
    await tester.pumpAndSettle();
    await tester.tap(stop);
    await tester.pumpAndSettle();
  }

  testWidgets('My rhythm: the gym page, its ring time and how it reaches you', (
    tester,
  ) async {
    await open(tester);
    await openStop(tester, '8:30 am, Gym');
    // The last tasks, the buffer and the ring time together.
    await tester.runAsync(
      () => Scrollable.ensureVisible(
        tester.element(find.text('Alarm rings at')),
        alignment: 0.75,
      ),
    );
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings-commitment');
  });

  testWidgets('My rhythm: a task of the gym, with its small items', (
    tester,
  ) async {
    await open(tester);
    await openStop(tester, '8:30 am, Gym');
    final row = find.byWidgetPredicate(
      (w) =>
          w is Press &&
          (w.label?.startsWith('Head out to the gym, about') ?? false),
    );
    await tester.runAsync(
      () => Scrollable.ensureVisible(tester.element(row), alignment: 0.5),
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings-task');
  });

  testWidgets('My rhythm: deleting a small item, a task and the gym', (
    tester,
  ) async {
    Future<void> tap(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    await open(tester);
    await openStop(tester, '8:30 am, Gym');
    final row = find.byWidgetPredicate(
      (w) =>
          w is Press &&
          (w.label?.startsWith('Head out to the gym, about') ?? false),
    );
    await tester.runAsync(
      () => Scrollable.ensureVisible(tester.element(row), alignment: 0.5),
    );
    await tester.pumpAndSettle();
    await tap(row);
    await tester.enterText(
      find.byWidgetPredicate(
        (w) =>
            w is TextField && w.decoration?.hintText == 'Add something small',
      ),
      'Protein bar',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tap(find.text('Protein bar'));
    await expectScreen(tester, 'settings-item-delete');
    await tap(pressLabelled('Delete Protein bar'));
    await tap(find.text('Tap again'));
    await expectScreen(tester, 'settings-item-deleted');
    await tap(pressLabelled('Close Head out to the gym'));
    final foot = find.text('Delete gym');
    await tester.runAsync(() => tester.ensureVisible(foot));
    await tester.pumpAndSettle();
    await tester.pump(LogEdits.undoFor);
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings-commitment-foot');
    await tap(foot);
    await tap(find.text('Tap again to delete'));
    await expectScreen(tester, 'settings-commitment-deleted');
    await tester.pump(LogEdits.undoFor);
  });

  testWidgets('My rhythm: a routine shared from the gym', (tester) async {
    Future<void> tap(String label) async {
      final target = pressLabelled(label);
      await tester.runAsync(
        () => Scrollable.ensureVisible(tester.element(target), alignment: 0.5),
      );
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    final own = ownTasksOnly;
    server.routes['/api/routines'] = own
        .copyWith(
          wake: own.wake.copyWith(on: true, days: 0x1f),
          commitments: [own.commitments.single.copyWith(days: 0x15)],
        )
        .toJson();
    await open(tester);
    await openStop(tester, '8:30 am, Gym');
    await tap('Add a routine to Gym');
    await tap('Brush my teeth, ~3 min');
    await tap('Put on gym clothes, ~5 min');
    await expectScreen(tester, 'settings-routine-make');
    await tap('Make this routine');
    await tap('Close Add a routine');
    final row = find.byWidgetPredicate(
      (w) =>
          w is Press &&
          (w.label?.startsWith('Put on gym clothes, about') ?? false),
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tap('More: Takes about');
    await expectScreen(tester, 'settings-task-shared');
    await tap('Close Put on gym clothes');
    await expectScreen(tester, 'settings-commitment-shared');
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tap('Change it everywhere');
    await expectScreen(tester, 'settings-routine');
    await tap('Back to My rhythm');
    await tester.runAsync(
      () => Scrollable.ensureVisible(
        tester.element(find.text('ROUTINES')),
        alignment: 0.5,
      ),
    );
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings-routines');
  });

  testWidgets('My rhythm: the wake up page', (tester) async {
    await open(tester);
    await openStop(tester, '7:45 am, Wake up');
    await expectScreen(tester, 'settings-wake');
  });

  testWidgets('My rhythm: the food nudges page', (tester) async {
    await open(tester, phone: FakePhoneAlarms(allowed: _all));
    await openStop(tester, 'every 3h, Food nudges');
    await expectScreen(tester, 'settings-food');
  });

  // The get-ready checklist (ADR 0031): Brush my teeth done, Fill my water bottle skipped.
  const progress = {'teeth': ReadyStatus.done, 'water': ReadyStatus.skipped};

  testWidgets('Get ready checklist, on track', (tester) async {
    await open(
      tester,
      link: 'ankr://app/ready?run=r1',
      ready: FakePhoneReady(
        gymRun(startAt: at('2026-12-14T14:50'), statuses: progress),
      ),
    );
    await expectScreen(tester, 'ready');
  });

  testWidgets('Get ready list as a header over every screen', (tester) async {
    await open(
      tester,
      ready: FakePhoneReady(
        gymRun(startAt: at('2026-12-14T14:50'), statuses: progress),
      ),
      newCamera: () => FakeCamera(const CameraLive()),
    );
    await expectScreen(tester, 'header-today');
    await go(tester, 'Days');
    await expectScreen(tester, 'header-days');
    await go(tester, 'Add a log');
    await expectScreen(tester, 'header-add');
  });

  testWidgets('Get ready checklist, not today', (tester) async {
    await open(
      tester,
      link: 'ankr://app/ready?run=r1',
      ready: FakePhoneReady(
        gymRun(startAt: at('2026-12-14T14:50'), statuses: progress),
      ),
    );
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'ready-more');
    await tester.tap(find.text('Not today'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await expectScreen(tester, 'ready-not-today');
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Get ready checklist, small items', (tester) async {
    await open(
      tester,
      link: 'ankr://app/ready?run=r1',
      ready: FakePhoneReady(
        gymRun(
          startAt: at('2026-12-14T14:50'),
          statuses: {...progress, 'clothes': ReadyStatus.done},
          items: const {
            'bag': [
              ReadyItem('Protein bar'),
              ReadyItem('Headphones', ReadyStatus.done),
              ReadyItem('Lock', ReadyStatus.skipped),
            ],
            'out': [ReadyItem('Keys'), ReadyItem('Water bottle')],
          },
        ),
      ),
    );
    await expectScreen(tester, 'ready-items');

    // Swiped done too early: the task stays and says what's left.
    await tester.drag(find.text('Pack my gym bag'), const Offset(300, 0));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'ready-items-left');
  });

  testWidgets('Get ready checklist, opened on Mental preparation', (
    tester,
  ) async {
    await open(
      tester,
      link: 'ankr://app/ready?run=r1',
      ready: FakePhoneReady(gymRun(startAt: at('2026-12-14T14:55'), prep: 5)),
    );
    await expectScreen(tester, 'ready-prep');
  });

  testWidgets('My rhythm: Mental preparation, first on every list', (
    tester,
  ) async {
    await open(tester);
    await openStop(tester, '8:30 am, Gym');
    await tester.tap(
      find.byWidgetPredicate(
        (w) =>
            w is Press &&
            (w.label?.startsWith('Mental preparation, about') ?? false),
      ),
    );
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings-prep');
  });

  testWidgets('Get ready checklist, a task held and dragged', (tester) async {
    await open(
      tester,
      link: 'ankr://app/ready?run=r1',
      ready: FakePhoneReady(gymRun(startAt: at('2026-12-14T14:50'))),
    );
    final hold = await tester.startGesture(
      tester.getCenter(find.text('Pack my gym bag')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await hold.moveBy(const Offset(0, -20));
    await tester.pump();
    await hold.moveBy(const Offset(0, -22));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'ready-drag');
    await hold.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Get ready checklist, a step added along the way', (
    tester,
  ) async {
    await open(
      tester,
      link: 'ankr://app/ready?run=r1',
      ready: FakePhoneReady(
        gymRun(startAt: at('2026-12-14T14:50'), statuses: progress),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Add a step'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'ready-add');
    await tester.enterText(find.byType(EditableText), 'Take the trash out');
    await tester.pumpAndSettle();
    await expectScreen(tester, 'ready-add-named');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'ready-added');
  });

  testWidgets('Get ready checklist, behind, with risk colours', (tester) async {
    await open(
      tester,
      link: 'ankr://app/ready?run=r1',
      ready: FakePhoneReady(
        gymRun(startAt: at('2026-12-14T14:31'), statuses: progress),
      ),
    );
    await expectScreen(tester, 'ready-behind');
  });

  testWidgets('My rhythm after an update reset the permissions', (
    tester,
  ) async {
    await open(tester, phone: FakePhoneAlarms(allowed: {'exact'}));
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings-needs');
  });

  testWidgets('My rhythm with a line per missing permission', (tester) async {
    await open(tester, phone: FakePhoneAlarms(allowed: {'notifications'}));
    await openStop(tester, 'every 3h, Food nudges');
    await tester.scrollUntilVisible(
      find.text(grantText(PhonePermission.fullscreen)),
      300,
      scrollable: _page,
    );
    await tester.pumpAndSettle();
    await expectScreen(tester, 'settings-grant');
  });

  testWidgets('Account sheet inside the app', (tester) async {
    await open(
      tester,
      phone: FakePhoneAlarms(allowed: _all, appVersion: 'v0.30.139'),
    );
    await tester.tap(pressLabelled('My rhythm settings'));
    await tester.pumpAndSettle();
    await tester.tap(pressLabelled('Account'));
    await tester.pumpAndSettle();
    await expectScreen(tester, 'account');
  });

  testWidgets('Edit and delete, on Today and Looking back', (tester) async {
    server.routes['/api/runs'] = {
      'runs': [
        {
          'id': 'w1',
          'day': monday,
          'updatedAt': 1,
          'body': {
            'kind': 'wake',
            'rangAt': at('2026-12-14T07:45'),
            'snoozes': 0,
            'upAt': at('2026-12-14T07:52'),
            'stillUpAt': null,
            'rangAgain': false,
          },
        },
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
            'arrivedAt': at('2026-12-14T08:28'),
            'skipped': false,
            'tasks': [
              {
                'taskId': 'teeth',
                'name': 'Brush my teeth',
                'plannedMinutes': 3,
                'status': 'done',
                'startedAt': at('2026-12-14T08:01'),
                'at': at('2026-12-14T08:04'),
              },
            ],
          },
        },
      ],
    };
    Future<void> tap(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    await open(tester);
    await tap(find.text('Ready for gym'));
    await expectScreen(tester, 'edit-gym-open');
    await tap(pressLabelled('Edit Gym'));
    await expectScreen(tester, 'edit-gym-sheet');
    await tap(find.text('Delete gym'));
    await expectScreen(tester, 'edit-gym-armed');
    await tap(find.text('Tap again to delete'));
    await expectScreen(tester, 'edit-gym-deleted');
    await tap(find.text('Undo'));

    await tap(find.text('Up'));
    await expectScreen(tester, 'edit-wake-open');
    await tap(pressLabelled('Edit wake-up'));
    await expectScreen(tester, 'edit-wake');
    await tap(find.text('Done'));

    await tap(pressLabelled('Open Lunch, 12:10'));
    await expectScreen(tester, 'edit-log-open');
    await tap(pressLabelled('Edit Lunch'));
    await expectScreen(tester, 'edit-log-sheet');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(pressLabelled('Close'));

    await go(tester, 'Days');
    await tap(find.text('1/5'));
    await expectScreen(tester, 'edit-days-gym');
  });

  group('the gym at any time (ADR 0042)', () {
    // The gym's list started at 8:01 and was left after two steps.
    final missed = usualGym(
      skipped: true,
      done: {'teeth': '08:04', 'clothes': '08:09'},
    );

    void runs(List<DayRun> runs) => server.routes['/api/runs'] = {
      'from': '2026-11-17',
      'to': monday,
      'runs': [for (final r in runs) asAnswered(r)],
    };

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    Finder choice(String title) => find.byWidgetPredicate(
      (w) => w is Press && (w.label?.startsWith('$title. ') ?? false),
    );

    testWidgets('from the + button to the list', (tester) async {
      runs([missed]);
      final phone = FakePhoneReady(null);
      await open(
        tester,
        ready: phone,
        newCamera: () => FakeCamera(const CameraLive()),
      );
      await go(tester, 'Add a log');
      await expectScreen(tester, 'add');
      await tap(tester, find.text('Gym and more'));
      await expectScreen(tester, 'add-more');
      await tap(tester, choice('Gym'));
      await expectScreen(tester, 'any-time');
      await tap(tester, choice('Later today'));
      await expectScreen(tester, 'any-time-later');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, choice('Gym'));
      await tap(tester, choice('I already went'));
      await expectScreen(tester, 'any-time-went');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, choice('Gym'));
      await tap(tester, choice('Go now'));
      await expectScreen(tester, 'ready-any-time');
    });

    testWidgets('set for later, on Today', (tester) async {
      runs([missed, byHand()]);
      await open(tester);
      await expectScreen(tester, 'today-gym-later');
      await tap(
        tester,
        pressLabelled('Gym, Today only · alarm at 5:03. Change it'),
      );
      await expectScreen(tester, 'any-time-change');
    });

    testWidgets('gone to later: each step at its own time', (tester) async {
      runs([
        missed,
        byHand(
          startedAt: '16:58',
          arrivedAt: '17:24',
          done: {'water': '17:01', 'bag': '17:06', 'out': '17:14'},
        ),
      ]);
      await open(tester, now: '2026-12-14T17:40');
      await expectScreen(tester, 'today-gym-went');
      await tap(tester, find.text('Ready for gym'));
      await expectScreen(tester, 'today-gym-went-open');
      await go(tester, 'Days');
      await tap(tester, find.text('5/5'));
      await expectScreen(tester, 'days-gym-later');
    });
  });

  group('When to eat (ADR 0047)', () {
    Finder starting(String label) => find.byWidgetPredicate(
      (w) => w is Press && (w.label?.startsWith(label) ?? false),
    );

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.ensureVisible(what);
      await tester.pumpAndSettle();
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    setUp(
      () => server.routes['/api/days/$monday'] = <String, Object?>{
        ...mondayAnswer(),
        'entries': <Object>[],
      },
    );

    testWidgets('asked the night before', (tester) async {
      await open(
        tester,
        now: '2026-12-14T21:00',
        newCamera: () => FakeCamera(const CameraLive()),
      );
      tester.view.physicalSize = const Size(400, 1280);
      await go(tester, 'Add a log');
      await tap(tester, find.text('Gym and more'));
      await tap(tester, starting('Be somewhere on time'));
      await tester.enterText(find.byType(TextField).first, 'Appointment');
      for (var i = 0; i < 20; i++) {
        await tap(tester, pressLabelled('Earlier'));
      }
      await expectScreen(tester, 'eat-setup');
      await tap(tester, starting('Bring it with me'));
      await tap(tester, pressLabelled('More: Time to pack'));
      await expectScreen(tester, 'eat-setup-bring');
    });

    testWidgets('asked by Get ready now', (tester) async {
      await open(
        tester,
        now: '2026-12-14T09:00',
        newCamera: () => FakeCamera(const CameraLive()),
      );
      await go(tester, 'Add a log');
      await tap(tester, find.text('Gym and more'));
      await tap(tester, starting('Get ready now, 20 minutes'));
      await expectScreen(tester, 'eat-now');
    });

    testWidgets('a step on the live list, changed there', (tester) async {
      final phone = FakePhoneReady(appointment());
      await open(
        tester,
        now: '2026-12-14T09:03',
        link: 'ankr://app/ready?run=r1',
        ready: phone,
      );
      await expectScreen(tester, 'eat-list');
      await tap(tester, starting('Breakfast'));
      await expectScreen(tester, 'eat-change');
      await tap(tester, starting('Bring it with me'));
      await tap(tester, pressLabelled('More: Time to pack'));
      await tap(tester, find.text('Set'));
      await expectScreen(tester, 'eat-list-bring');
      await tap(tester, starting('Breakfast'));
      await tap(tester, starting('Before I go'));
      await tap(tester, find.text('Set'));
      await phone.ate(0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.byType(ReadyHeader));
      await expectScreen(tester, 'eat-eating');
    });
  });

  group('Get ready now (ADR 0044)', () {
    const prep = SharedRoutine(
      id: 'prep',
      name: 'Shower and get ready',
      tasks: [
        RoutineTask(id: 'shower', name: 'Take a shower', minutes: 10),
        RoutineTask(id: 'dress', name: 'Get dressed', minutes: 5),
        RoutineTask(id: 'hair', name: 'Do my hair', minutes: 8),
        RoutineTask(id: 'bag', name: 'Pack my bag', minutes: 4),
      ],
    );

    Finder starting(String label) => find.byWidgetPredicate(
      (w) => w is Press && (w.label?.startsWith(label) ?? false),
    );

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    testWidgets('from the + button to being ready', (tester) async {
      final usual = routinesFrom(server.routes['/api/routines']);
      server.routes['/api/routines'] = usual
          .copyWith(shared: [...usual.shared, prep])
          .toJson();
      await open(
        tester,
        ready: FakePhoneReady(null),
        newCamera: () => FakeCamera(const CameraLive()),
      );
      await go(tester, 'Add a log');
      await tap(tester, find.text('Gym and more'));
      await tap(tester, starting('Get ready now, 20 minutes'));
      await expectScreen(tester, 'now-fits');
      await tap(tester, starting('Shower and get ready'));
      await expectScreen(tester, 'now-too-long');
      await tap(tester, starting('Do my hair'));
      await tap(tester, find.text('30'));
      await tap(tester, find.text('Be there in'));
      await expectScreen(tester, 'now-there');
      await tap(tester, find.text('Be ready in'));
      await tap(tester, find.text('Start'));
      await expectScreen(tester, 'now-list');
      await tester.ensureVisible(find.text("I'm ready"));
      await tap(tester, find.text("I'm ready"));
      await expectScreen(tester, 'now-ready');
      await tester.drag(find.text("I'm ready"), const Offset(300, 0));
      await tester.pumpAndSettle();
      await expectScreen(tester, 'now-done');
      // It closes by itself.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  });

  group('Be somewhere on time (ADR 0043)', () {
    /// The usual week, with [more] in it.
    void routines(List<Commitment> more) {
      final usual = routinesFrom(server.routes['/api/routines']);
      server.routes['/api/routines'] = usual
          .copyWith(commitments: [...usual.commitments, ...more])
          .toJson();
    }

    Future<void> tap(WidgetTester tester, Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    Finder starting(String label) => find.byWidgetPredicate(
      (w) => w is Press && (w.label?.startsWith(label) ?? false),
    );

    testWidgets('set up from the + button', (tester) async {
      await open(tester, newCamera: () => FakeCamera(const CameraLive()));
      await go(tester, 'Add a log');
      await tap(tester, find.text('Gym and more'));
      await tap(tester, starting('Be somewhere on time'));
      await tester.enterText(find.byType(TextField).first, 'movie');
      // Wednesday, with a gym.
      await tap(tester, starting('Wed'));
      await expectScreen(tester, 'once-setup');
      await tester.drag(_page, const Offset(0, -600));
      await tester.pumpAndSettle();
      await tap(tester, find.text('No gym Wed'));
      await expectScreen(tester, 'once-setup-no-gym');
      await tap(tester, find.text('Set for Wednesday'));
      await expectScreen(tester, 'once-set');
      await tester.pump(const Duration(seconds: 8));
    });

    testWidgets('one before the wake alarm, changed from My rhythm', (
      tester,
    ) async {
      routines([
        movie(
          date: '2026-12-16',
          skips: ['gym'],
          wakeMinutes: 400,
        ).copyWith(name: 'Airport', startMinutes: 480, endMinutes: 540),
        movie(date: '2026-12-31'),
      ]);
      await open(tester);
      tester.view.physicalSize = const Size(400, 1280);
      await tap(tester, pressLabelled('My rhythm settings'));
      await tap(tester, starting('Wednesday'));
      await expectScreen(tester, 'once-my-rhythm');
      await tap(tester, starting('8 am, Airport'));
      await expectScreen(tester, 'once-change');
    });

    testWidgets('on Today the evening before', (tester) async {
      routines([movie()]);
      await open(tester, now: '2026-12-14T18:10');
      await expectScreen(tester, 'once-tomorrow');
    });

    testWidgets('on Today, on the way', (tester) async {
      routines([movie(date: monday)]);
      server.routes['/api/runs'] = {
        'from': '2026-11-17',
        'to': monday,
        'runs': [
          asAnswered(
            movieRun(
              leftAt: '14:24',
              done: {'teeth': '14:14', 'dress': '14:18', 'snacks': '14:22'},
            ),
          ),
        ],
      };
      await open(tester, now: '2026-12-14T14:40');
      await expectScreen(tester, 'once-today');
    });

    ReadyRun list({
      Map<String, ReadyStatus> statuses = const {},
      String? current,
    }) => ReadyRun(
      id: 'r1',
      name: 'Movie',
      startAt: at('2026-12-14T15:00'),
      endAt: at('2026-12-14T16:00'),
      leaveAt: at('2026-12-14T14:25'),
      oneTime: true,
      done: false,
      current: current,
      tasks: [
        for (final t in movie().tasks)
          ReadyTask(
            id: t.id,
            name: t.name,
            minutes: t.minutes,
            status: statuses[t.id] ?? ReadyStatus.open,
          ),
      ],
    );
    const all = {
      'teeth': ReadyStatus.done,
      'dress': ReadyStatus.done,
      'snacks': ReadyStatus.done,
    };

    for (final (name, now, run) in [
      (
        'steps',
        '2026-12-14T14:14',
        () => list(statuses: {'teeth': ReadyStatus.done}, current: 'dress'),
      ),
      ('leave', '2026-12-14T14:22', () => list(statuses: all, current: leave)),
    ]) {
      testWidgets('the list: $name', (tester) async {
        await open(
          tester,
          now: now,
          link: 'ankr://app/ready?run=r1',
          ready: FakePhoneReady(run()),
        );
        await expectScreen(tester, 'once-ready-$name');
      });
    }

    testWidgets('the list: another time (ADR 0046)', (tester) async {
      await open(
        tester,
        now: '2026-12-14T14:14',
        link: 'ankr://app/ready?run=r1',
        ready: FakePhoneReady(
          list(statuses: {'teeth': ReadyStatus.done}, current: 'dress'),
        ),
      );
      await tester.tap(find.text('at 2:25'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Later'));
      await tester.pumpAndSettle();
      await expectScreen(tester, 'once-ready-retime');
    });
  });
}
