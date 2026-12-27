// Seam: the Add page wired to the phone (widget: the whole app, signed in, with fakes for the
// camera, the photo library, photo preparation and the Worker, and a clock the test holds).
// Proves the camera runs only while the viewfinder shows and the app is in front, the shutter
// takes a still (or opens the camera app when the live camera can't run), the library and
// "No photo" lead to the review, a file that isn't a photo is refused with a word why, and Save
// puts the log in the outbox so Today shows it at once, with no signal, and sends it when the
// signal is back. Once a log is saved, asking for Add again always opens a new one. How a prepared photo is made is test/add/photo_prep_test.dart's business.

import 'dart:typed_data';

import 'package:ankr/add/camera.dart';
import 'package:ankr/add/photo_picker.dart';
import 'package:ankr/add/photo_prep.dart';
import 'package:ankr/app_services.dart';
import 'package:ankr/auth/token_store.dart';
import 'package:ankr/core/local_time.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/links/app_links.dart';
import 'package:ankr/main.dart';
import 'package:ankr/screens/add/add_page.dart';
import 'package:ankr/screens/add/saved.dart';
import 'package:ankr/screens/add/viewfinder.dart';
import 'package:ankr/shell/routes.dart';
import 'package:ankr/ui/orbit_button.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextField;
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import 'today_page_test.dart'
    show MovingClock, at, monday, mondayAnswer, png, pressLabelled, zone;

class FakeCamera extends AddCamera {
  FakeCamera(this.reachable);

  /// What a start ends in.
  CameraState reachable;
  CameraState _state = const CameraOff();
  int starts = 0;
  bool failCapture = false;

  @override
  CameraState get state => _state;

  @override
  Future<void> start() async {
    if (_state is CameraLive) return;
    starts += 1;
    _state = reachable;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    if (_state is CameraOff) return;
    _state = const CameraOff();
    notifyListeners();
  }

  @override
  Future<Uint8List> capture() async {
    if (failCapture) throw StateError('no still');
    return Uint8List.fromList(png);
  }

  @override
  Widget preview() => const SizedBox.expand(key: ValueKey('live'));
}

class FakePicker implements PhotoPicker {
  Uint8List? library = Uint8List.fromList(png);
  Uint8List? cameraApp = Uint8List.fromList(png);
  final calls = <String>[];

  @override
  Future<Uint8List?> fromLibrary() async {
    calls.add('library');
    return library;
  }

  @override
  Future<Uint8List?> fromCameraApp() async {
    calls.add('cameraApp');
    return cameraApp;
  }
}

/// Prepares instantly; bytes starting with 'x' aren't a photo.
Future<PreparedPhoto> fakePrepare(Uint8List raw) async {
  if (raw.isNotEmpty && raw.first == 0x78) {
    throw const FormatException('not an image');
  }
  return (bytes: Uint8List.fromList([0xFF, 0xD8, ...raw]), width: 1, height: 1);
}

final shutter = find.byWidgetPredicate(
  (w) => w is OrbitButton && w.label == 'Take a photo',
);

void main() {
  initTimeZones();

  late FakeServer server;
  late MovingClock clock;
  late FakeCamera camera;
  late FakePicker picker;
  late AppServices services;

  setUp(() {
    server = FakeServer()
      ..routes['/api/settings'] = {
        'tz': zone,
        'dayCutoffMinutes': 300,
        'alerts': <String, Object>{},
      }
      ..routes['/api/days/$monday'] = mondayAnswer()
      ..routes['/api/photos/e0-p0'] = png
      ..routes['/api/photos/e1-p0'] = png;
    clock = MovingClock(at('2026-12-14T14:22'));
    camera = FakeCamera(const CameraLive());
    picker = FakePicker();
  });

  Future<void> openAdd(WidgetTester tester) async {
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
      clock: clock,
      // Each Add has a camera of its own, and disposes it.
      newCamera: () => camera = FakeCamera(camera.reachable),
      picker: picker,
      prepare: fakePrepare,
      // No phone here: no nudge link to take.
      takeLink: () async => null,
      listenLinks: (_) {},
    );
    await tester.pumpWidget(AnkrApp(services: services, splash: false));
    await services.start();
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Add a log',
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Brings the signal back with a route for everything waiting, and lets the outbox send it.
  Future<void> deliver(WidgetTester tester) async {
    server.offline = false;
    for (final item in services.outbox.items) {
      switch (item) {
        case EntryItem(:final entryId):
          server.routes['/api/entries/$entryId'] = {'ok': true};
        case PhotoItem(:final entryId, :final photoId):
          server.routes['/api/entries/$entryId/photos/$photoId'] = {'ok': true};
        case NoteItem() ||
            DeleteEntryItem() ||
            CloseDayItem() ||
            RoutinesItem() ||
            RunItem():
          break;
      }
    }
    clock.at += 5000;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('the viewfinder shows the live camera and the time', (
    tester,
  ) async {
    await openAdd(tester);
    expect(find.text('What are you having?'), findsOneWidget);
    expect(find.text('MONDAY, DEC 14'), findsNothing);
    expect(find.text('Monday, Dec 14'), findsOneWidget);
    expect(find.byKey(const ValueKey('live')), findsOneWidget);
    expect(camera.state, isA<CameraLive>());
    expect(pressLabelled('No photo'), findsOneWidget);
  });

  testWidgets('the shutter takes a photo; Save shows it on Today at once, '
      'offline, and sends it when the signal is back', (tester) async {
    await openAdd(tester);
    await tester.tap(shutter);
    await tester.pumpAndSettle();

    // The review: named among the day's logs, the camera off.
    expect(find.text('Afternoon snack'), findsOneWidget);
    expect(pressLabelled('When you ate: 2:22 pm'), findsOneWidget);
    expect(pressLabelled('Retake photo 1'), findsOneWidget);
    expect(camera.state, isA<CameraOff>());

    server.offline = true;
    await tester.enterText(find.byType(EditableText), 'Apple');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // A moment that says when to eat next, then Today by itself.
    expect(find.text('Afternoon snack saved'), findsOneWidget);
    expect(
      find.text('Next: something around 5:22 to 6:22 pm.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    expect(find.byType(AddPage), findsNothing);
    expect(find.text('Afternoon snack'), findsWidgets);
    expect(find.text('Apple'), findsOneWidget);
    expect(services.outbox.items, hasLength(2));
    expect(find.text('On phone'), findsOneWidget, reason: 'waiting to send');

    // Signal returns: the entry, then its photo, go to the Worker.
    final (entryId, photoId) = (
      services.outbox.items.whereType<EntryItem>().single.entryId,
      services.outbox.items.whereType<PhotoItem>().single.photoId,
    );
    await deliver(tester);
    expect(services.outbox.items, isEmpty);
    expect(find.text('On phone'), findsNothing);
    expect(
      server.requests.map((r) => '${r.method} ${r.url.path}'),
      containsAllInOrder([
        'PUT /api/entries/$entryId',
        'PUT /api/entries/$entryId/photos/$photoId',
      ]),
    );
    // Still on Today between the send and the server's next answer.
    expect(find.text('Apple'), findsOneWidget);
  });

  testWidgets('without the live camera, the shutter opens the camera app', (
    tester,
  ) async {
    camera.reachable = const CameraUnavailable(CameraProblem.denied);
    await openAdd(tester);
    expect(
      find.text(
        'Camera access is off for Ankr, so the button opens your camera app.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('live')), findsNothing);

    await tester.tap(shutter);
    await tester.pumpAndSettle();
    expect(picker.calls, ['cameraApp']);
    expect(find.text('Afternoon snack'), findsOneWidget);
  });

  testWidgets('a library photo leads to the review; backing out stays put', (
    tester,
  ) async {
    await openAdd(tester);
    picker.library = null;
    await tester.tap(pressLabelled('Choose from photos'));
    await tester.pumpAndSettle();
    expect(find.text('What are you having?'), findsOneWidget);

    picker.library = Uint8List.fromList(png);
    await tester.tap(pressLabelled('Choose from photos'));
    await tester.pumpAndSettle();
    expect(find.text('Afternoon snack'), findsOneWidget);
  });

  testWidgets('a file that isn’t a photo is refused with a word why', (
    tester,
  ) async {
    await openAdd(tester);
    picker.library = Uint8List.fromList('xml'.codeUnits);
    await tester.tap(pressLabelled('Choose from photos'));
    await tester.pumpAndSettle();
    expect(
      find.text('That photo couldn’t be opened. Try another.'),
      findsOneWidget,
    );
    expect(find.text('What are you having?'), findsOneWidget);
  });

  testWidgets('a still that didn’t take says so', (tester) async {
    await openAdd(tester);
    camera.failCapture = true;
    await tester.tap(shutter);
    await tester.pumpAndSettle();
    expect(find.text('That photo didn’t take. Try again.'), findsOneWidget);
  });

  testWidgets('No photo saves a log without one', (tester) async {
    await openAdd(tester);
    await tester.tap(pressLabelled('No photo'));
    await tester.pumpAndSettle();
    expect(find.text('Afternoon snack'), findsOneWidget);
    expect(pressLabelled('Retake photo 1'), findsNothing);

    server.offline = true;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(services.outbox.items, hasLength(1));
    // A tap skips the saved moment.
    await tester.tap(find.text('Afternoon snack saved'));
    await tester.pumpAndSettle();
    expect(find.byType(AddPage), findsNothing);
    expect(find.text('2:22'), findsWidgets);
    await deliver(tester);
    expect(services.outbox.items, isEmpty);
  });

  testWidgets('Add photo opens the viewfinder again; back returns to the '
      'review', (tester) async {
    await openAdd(tester);
    await tester.tap(shutter);
    await tester.pumpAndSettle();
    expect(camera.starts, 1);

    await tester.tap(pressLabelled('Add photo'));
    await tester.pumpAndSettle();
    expect(find.byType(Viewfinder), findsOneWidget);
    expect(pressLabelled('No photo'), findsNothing);
    expect(camera.starts, 2);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Viewfinder), findsNothing);
    expect(camera.state, isA<CameraOff>());

    await tester.tap(pressLabelled('Add photo'));
    await tester.pumpAndSettle();
    await tester.tap(shutter);
    await tester.pumpAndSettle();
    expect(pressLabelled('Retake photo 2'), findsOneWidget);
  });

  /// Logs with "No photo" up to the saved moment, with the time to go back to Today still running.
  Future<void> saveALog(WidgetTester tester) async {
    await openAdd(tester);
    await tester.tap(pressLabelled('No photo'));
    await tester.pumpAndSettle();
    server.offline = true;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Afternoon snack saved'), findsOneWidget);
  }

  /// A new log is ready to take, and the last one's timer doesn't take it away.
  Future<void> expectFreshLog(WidgetTester tester) async {
    await tester.pumpAndSettle();
    expect(find.text('Afternoon snack saved'), findsNothing);
    expect(find.byKey(const ValueKey('live')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: savedScreenMs));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('live')), findsOneWidget);
    await deliver(tester);
    // Coming back to the app tried to send again, so the next try may be the longer wait.
    await tester.pump(const Duration(seconds: 15));
    expect(services.outbox.items, isEmpty);
  }

  testWidgets('Log food opens the camera when the phone was put away on the '
      'saved moment', (tester) async {
    await saveALog(tester);
    // Hidden, the app draws nothing: the return to Today comes due with no frame to show it.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(milliseconds: savedScreenMs));
    services.links.put(const AppLink(AppPage.add));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await expectFreshLog(tester);
  });

  testWidgets('Log food opens the camera while the saved moment still shows', (
    tester,
  ) async {
    await saveALog(tester);
    services.links.put(const AppLink(AppPage.add));
    await expectFreshLog(tester);
  });

  testWidgets('the Add button opens the camera while the saved moment still '
      'shows', (tester) async {
    await saveALog(tester);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Add a log',
      ),
    );
    await expectFreshLog(tester);
  });

  testWidgets('Log food keeps a log that isn’t saved yet', (tester) async {
    await openAdd(tester);
    await tester.tap(shutter);
    await tester.pumpAndSettle();
    services.links.put(const AppLink(AppPage.add));
    await tester.pumpAndSettle();
    expect(pressLabelled('Retake photo 1'), findsOneWidget);
  });

  testWidgets('the camera stops while the app is hidden', (tester) async {
    await openAdd(tester);
    expect(camera.state, isA<CameraLive>());
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(camera.state, isA<CameraOff>());
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(camera.state, isA<CameraLive>());
  });

  testWidgets('within an hour of lunch, the photo joins it; the chip makes it '
      'separate', (tester) async {
    clock.at = at('2026-12-14T12:40');
    await openAdd(tester);
    await tester.tap(shutter);
    await tester.pumpAndSettle();

    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('With 12:10 lunch'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    expect(find.text('4/4'), findsOneWidget, reason: 'lunch had 3 photos');
    expect(find.text('Note on this lunch'), findsOneWidget);

    await tester.tap(pressLabelled('Make it separate from 12:10 lunch'));
    await tester.pumpAndSettle();
    expect(find.text('Afternoon snack'), findsOneWidget);
    expect(find.text('Add to 12:10 lunch'), findsOneWidget);
    expect(find.text('NEW'), findsNothing);

    await tester.tap(pressLabelled('Add to 12:10 lunch'));
    await tester.pumpAndSettle();
    server.offline = true;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Added to lunch'), findsOneWidget);
    expect(
      find.text(
        'Your next window still counts from 12:10: around 3:10 to 4:10.',
      ),
      findsOneWidget,
    );
    final items = services.outbox.items;
    expect(items.whereType<EntryItem>(), isEmpty);
    expect(items.whereType<PhotoItem>().single.entryId, 'e1');
    await deliver(tester);
  });

  testWidgets('the time can be set earlier today with the phone’s picker', (
    tester,
  ) async {
    await openAdd(tester);
    await tester.tap(pressLabelled('No photo'));
    await tester.pumpAndSettle();
    expect(find.text('Afternoon snack'), findsOneWidget);

    await tester.tap(pressLabelled('When you ate: 2:22 pm'));
    await tester.pumpAndSettle();
    // Type it rather than turn the dial.
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    // The picker's hour and minute fields come after the review's note.
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '11');
    await tester.enterText(fields.at(2), '05');
    await tester.tap(find.text('AM'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(pressLabelled('When you ate: 11:05 am'), findsOneWidget);
    expect(
      find.text('Morning snack'),
      findsOneWidget,
      reason: 'renamed by its new time',
    );

    // A later clock time would be last night, a day that has ended.
    await tester.tap(pressLabelled('When you ate: 11:05 am'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '3');
    await tester.enterText(find.byType(TextField).at(2), '00');
    await tester.tap(find.text('PM'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text(otherDay), findsOneWidget);
    expect(pressLabelled('When you ate: 11:05 am'), findsOneWidget);
  });
}
