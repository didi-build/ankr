// Seam: the get-ready checklist (lib/screens/ready/) in the whole app, opened by a commitment
// alarm's Start link (ankr://app/ready?run=…), against a fake of the phone's checklist
// (CommitmentRun.java's steps, played in Dart). Proves the link opens it over Today, swipes and
// taps reach the phone and redraw from its answer, the last step ends it, its time can move, and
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
import 'today_page_test.dart' show MovingClock, at, pressLabelled, zone;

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

  Future<void> notToday(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not today'));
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
    expect(find.text('Head out to the gym'), findsOneWidget);
    expect(find.text("I'm at the gym"), findsNothing, reason: 'nobody asks');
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

  testWidgets('Not starting yet: the list waits for Start (ADR 0052)', (
    tester,
  ) async {
    phone = FakePhoneReady(
      gymRun(startAt: at('2026-12-14T08:30'), waiting: true),
    );
    await open(tester);
    expect(find.text('NOT STARTED · '), findsOneWidget);
    expect(find.text('NOW · '), findsNothing);

    // Another step first is still not a start.
    await tester.tap(find.text('Put on gym clothes'));
    await tester.pumpAndSettle();
    expect(find.text('NOT STARTED · '), findsOneWidget);

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(phone.steps, ['pick clothes', 'start']);
    expect(find.text('NOW · '), findsOneWidget);
    expect(find.text('Start'), findsNothing);
  });

  testWidgets('a step swiped done without Start is done, and the next is on', (
    tester,
  ) async {
    phone = FakePhoneReady(
      gymRun(startAt: at('2026-12-14T08:30'), waiting: true),
    );
    await open(tester);
    await swipe(tester, 'Brush my teeth', 300);
    expect(phone.steps, ['done']);
    expect(find.text('NOW · '), findsOneWidget);
    expect(find.text('Start'), findsNothing);
  });

  testWidgets('Not today, behind the dots, lets it go; then the page closes', (
    tester,
  ) async {
    await open(tester);
    await swipe(tester, 'Brush my teeth', 300);
    await notToday(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(phone.steps, ['done', 'notToday']);
    expect(find.text('No gym today.'), findsOneWidget);
    expect(find.text('Put on gym clothes'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('No gym today.'), findsNothing);
    expect(find.text('Head out to the gym'), findsNothing);
  });

  testWidgets('the sheet keeps the list by its button and by back', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Not today'), findsNothing);
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep the list'));
    await tester.pumpAndSettle();
    expect(find.text('Not today'), findsNothing);
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Not today'), findsNothing);
    expect(find.text('Head out to the gym'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Head out to the gym'), findsNothing);
    expect(phone.steps, isEmpty);
  });

  testWidgets('Undo brings the checklist back as it was', (tester) async {
    await open(tester);
    await swipe(tester, 'Brush my teeth', 300);
    await notToday(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Undo'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(phone.steps, ['done', 'notToday', 'reopen']);
    expect(find.text('8 min ahead'), findsOneWidget);
    expect(find.text('No gym today.'), findsNothing);
  });

  testWidgets('one the phone has closed since is not shown', (tester) async {
    final r = phone.run!;
    phone.run = ReadyRun(
      id: r.id,
      name: r.name,
      startAt: r.startAt,
      tasks: r.tasks,
      current: null,
      done: true,
    );
    await open(tester);
    expect(find.text('Head out to the gym'), findsNothing);
    expect(find.text('At the gym.'), findsNothing);
  });

  testWidgets('left open, it closes when the gym is over', (tester) async {
    phone = FakePhoneReady(
      gymRun(startAt: at('2026-12-14T08:30'), endAt: at('2026-12-14T09:30')),
    );
    await open(tester);
    expect(find.text('Head out to the gym'), findsOneWidget);
    final r = phone.run!;
    phone.run = ReadyRun(
      id: r.id,
      name: r.name,
      startAt: r.startAt,
      endAt: r.endAt,
      tasks: r.tasks,
      current: null,
      done: true,
    );
    await tester.pump(const Duration(minutes: 91));
    await tester.pumpAndSettle();
    expect(find.text('Head out to the gym'), findsNothing);
  });

  group('small items', () {
    // Pack my gym bag is current, with three things to grab.
    setUp(() {
      phone = FakePhoneReady(
        gymRun(
          startAt: at('2026-12-14T08:30'),
          current: 'bag',
          items: const {
            'bag': [
              ReadyItem('Protein bar'),
              ReadyItem('Headphones'),
              ReadyItem('Lock'),
            ],
            'out': [ReadyItem('Keys'), ReadyItem('Phone')],
          },
        ),
      );
    });

    testWidgets('a later task lists its own on one line', (tester) async {
      await open(tester);
      expect(find.text('Keys · Phone'), findsOneWidget);
      expect(find.text('Protein bar'), findsOneWidget);
    });

    testWidgets('the task waits until each is ticked or skipped', (
      tester,
    ) async {
      await open(tester);
      await swipe(tester, 'Pack my gym bag', 300);
      expect(phone.steps, isEmpty, reason: 'nothing is done yet');
      expect(find.text('Tick or skip these 3 first'), findsOneWidget);

      await tester.tap(find.text('Protein bar'));
      await tester.pumpAndSettle();
      await swipe(tester, 'Headphones', 200);
      expect(find.text('Tick or skip the last one first'), findsOneWidget);
      await swipe(tester, 'Lock', -200);
      expect(phone.steps, [
        'itemDone bag 0',
        'itemDone bag 1',
        'itemSkip bag 2',
      ]);
      expect(find.text('NOW · '), findsOneWidget, reason: 'the task stays');

      await swipe(tester, 'Pack my gym bag', 300);
      expect(phone.steps.last, 'done');
      expect(phone.run!.tasks[3].status, ReadyStatus.done);
    });

    testWidgets('skipping the task needs no answer about them', (tester) async {
      await open(tester);
      await swipe(tester, 'Pack my gym bag', -300);
      expect(phone.steps, ['skip']);
      expect(phone.run!.tasks[3].status, ReadyStatus.skipped);
    });

    testWidgets('a ticked one swiped left is Not done; a tap brings a skipped '
        'one back', (tester) async {
      await open(tester);
      await tester.tap(find.text('Protein bar'));
      await tester.pumpAndSettle();
      await swipe(tester, 'Protein bar', -200);
      await tester.tap(find.text('Not done'));
      await tester.pumpAndSettle();
      expect(phone.steps, ['itemDone bag 0', 'itemOpen bag 0']);

      await swipe(tester, 'Lock', -200);
      await swipe(tester, 'Lock', -300);
      expect(phone.steps.last, 'itemSkip bag 2', reason: 'the task stays');
      await tester.tap(find.text('Lock'));
      await tester.pumpAndSettle();
      expect(phone.steps.last, 'itemOpen bag 2');
    });

    testWidgets('a task marked Not done is current again, its ticks kept', (
      tester,
    ) async {
      await open(tester);
      for (final name in ['Protein bar', 'Headphones', 'Lock']) {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
      }
      await swipe(tester, 'Pack my gym bag', 300);
      await swipe(tester, 'Pack my gym bag', -200);
      await tester.tap(find.text('Not done'));
      await tester.pumpAndSettle();
      expect(phone.run!.current, 'bag');
      expect(phone.run!.tasks[3].items.every((i) => !i.open), isTrue);
      expect(find.text('Protein bar'), findsOneWidget);
    });

    testWidgets('TalkBack can tick, skip and bring back each one', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(find.bySemanticsLabel('Protein bar. Tick'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Pack my gym bag, now. Tick or skip')),
        findsOneWidget,
      );
      await tester.tap(find.text('Protein bar'));
      await swipe(tester, 'Lock', -200);
      expect(find.bySemanticsLabel('Protein bar, done'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Lock, skipped. Bring it back'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('hold and drag', () {
    // Holds [title], then drags it by [dy].
    Future<void> drag(WidgetTester tester, String title, double dy) async {
      final hold = await tester.startGesture(
        tester.getCenter(find.text(title)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await hold.moveBy(Offset(0, dy / 2));
      await tester.pump();
      await hold.moveBy(Offset(0, dy / 2));
      await tester.pumpAndSettle();
      await hold.up();
      await tester.pumpAndSettle();
    }

    List<String> order() => [for (final t in phone.run!.tasks) t.id];

    testWidgets('moves a later task, for this checklist only', (tester) async {
      await open(tester);
      await drag(tester, 'Pack my gym bag', -50);
      expect(phone.steps, ['move bag 2']);
      expect(order(), ['teeth', 'clothes', 'bag', 'water', 'out']);
      expect(phone.run!.current, 'teeth');
      expect(
        tester.getTopLeft(find.text('Pack my gym bag')).dy,
        lessThan(tester.getTopLeft(find.text('Fill my water bottle')).dy),
      );
      expect(services.outbox.latestRoutines, isNull, reason: 'My rhythm stays');
    });

    testWidgets('above the current task, it is the one to do now', (
      tester,
    ) async {
      await open(tester);
      await drag(tester, 'Fill my water bottle', -250);
      expect(order().first, 'water');
      expect(phone.run!.current, 'water');
    });

    testWidgets('the current task dragged down gives way to the next', (
      tester,
    ) async {
      await open(tester);
      await drag(tester, 'Brush my teeth', 90);
      expect(phone.run!.current, 'clothes');
      expect(order().first, 'clothes');
      // Still swiped as before.
      await swipe(tester, 'Put on gym clothes', 300);
      expect(phone.steps.last, 'done');
    });

    testWidgets('a done task stays where it is', (tester) async {
      await open(tester);
      await swipe(tester, 'Brush my teeth', 300);
      await drag(tester, 'Brush my teeth', 200);
      expect(phone.steps, ['done']);
    });
  });

  test('a snapshot reads each small item with its state', () {
    ReadyRun? read(Object? statuses) => ReadyRun.fromJson({
      'id': 'r1',
      'name': 'Gym',
      'startAt': 0,
      'tasks': [
        {
          'id': 'bag',
          'name': 'Pack my gym bag',
          'minutes': 5,
          'status': 'open',
          'items': ['Lock', 'Lock', 'Keys'],
          'itemStatus': ?statuses,
        },
      ],
    });
    List<ReadyStatus> states(ReadyRun? run) => [
      for (final i in run!.tasks.single.items) i.status,
    ];
    expect(states(read(['done', 'open', 'skipped'])), [
      ReadyStatus.done,
      ReadyStatus.open,
      ReadyStatus.skipped,
    ]);
    // A checklist begun before items were ticked.
    expect(states(read(null)), List.filled(3, ReadyStatus.open));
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

  testWidgets('the last step ends it, with Undo, then the page closes itself', (
    tester,
  ) async {
    phone.run = gymRun(
      startAt: at('2026-12-14T08:30'),
      statuses: {
        for (final id in ['teeth', 'clothes', 'water', 'bag'])
          id: ReadyStatus.done,
      },
    );
    await open(tester);
    await swipe(tester, 'Head out to the gym', 300);
    expect(find.text('All ready.'), findsOneWidget);
    expect(find.text('Done at 8:18.'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(phone.steps, ['done', 'reopen']);
    await swipe(tester, 'Head out to the gym', 300);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('All ready.'), findsNothing);
    expect(services.readyRun.value, isNull);
  });

  testWidgets('the time at the top moves, for this list only (ADR 0046)', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('at 8:30. Change the time'));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pumpAndSettle();
    }

    await tap('Earlier');
    await tap('Earlier');
    expect(find.text('5 min behind'), findsOneWidget, reason: 'said first');
    for (var i = 0; i < 5; i++) {
      await tap('Later');
    }
    expect(find.text('20 min ahead'), findsOneWidget);
    expect(phone.steps, isEmpty);
    await tester.tap(find.text('Set the time'));
    await tester.pumpAndSettle();
    expect(phone.steps, ['retime 15']);
    expect(find.text('at 8:45'), findsOneWidget);
    expect(find.text('45'), findsOneWidget);
  });

  testWidgets('Add a step: named, timed, and what it costs said first', (
    tester,
  ) async {
    await open(tester);
    Future<void> tap(Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    await tap(find.bySemanticsLabel('Add a step'));
    expect(find.text('With this, right on time'), findsOneWidget);
    await tap(find.text('Add'));
    expect(phone.steps, isEmpty, reason: 'it has no name yet');

    await tester.enterText(find.byType(EditableText), ' Take the trash out ');
    await tap(pressLabelled('More: Takes about'));
    expect(find.text('With this, 5 min behind'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tap(pressLabelled('Less: Takes about'));
    }
    expect(find.text('3 min'), findsOneWidget, reason: '10, 5, 4, 3');
    await tap(find.text('Add'));

    expect(phone.steps, ['add Take the trash out 3']);
    expect(find.text('Take the trash out'), findsOneWidget);
    expect(find.text('2 min ahead'), findsOneWidget);
    expect(phone.run!.current, 'teeth', reason: 'what was now still is');
  });

  testWidgets('Add a step closed without adding changes nothing', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.bySemanticsLabel('Add a step'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Trash');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(phone.steps, isEmpty);
    expect(find.text('Head out to the gym'), findsOneWidget);
  });

  testWidgets('a full list offers no more steps', (tester) async {
    final run = phone.run!;
    phone.run = ReadyRun(
      id: run.id,
      name: run.name,
      startAt: run.startAt,
      tasks: [
        for (var i = 0; i < 19; i++)
          ReadyTask(
            id: 't$i',
            name: 'Step $i',
            minutes: 1,
            status: ReadyStatus.open,
          ),
      ],
      current: 't0',
      done: false,
    );
    await open(tester);
    expect(find.text('Step 18'), findsOneWidget);
    expect(find.text('Add a step'), findsNothing);
  });

  testWidgets('a run the phone no longer has opens nothing', (tester) async {
    phone.run = null;
    await open(tester, link: 'ankr://app/ready?run=gone');
    expect(find.text('Brush my teeth'), findsNothing);
    expect(services.readyRun.value, isNull);
  });
}
