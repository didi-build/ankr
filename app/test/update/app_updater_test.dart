// Seam: the updater's steps (unit: fake GitHub, phone, clock and download). Proves only a newer
// build is offered, only by a build that updates itself, how often GitHub is asked, and that a tap
// downloads and opens the installer, again without a new offer after a failure.

import 'dart:async';

import 'package:ankr/core/local_time.dart';
import 'package:ankr/update/app_updater.dart';
import 'package:flutter_test/flutter_test.dart';

import '../screens/today_page_test.dart' show MovingClock;
import '../support/fakes.dart';

void main() {
  late FakeServer server;
  late FakePhoneUpdates phone;
  late MovingClock clock;
  late Completer<String> download;

  setUp(() {
    server = FakeServer()..routes[releasesPath] = [release(140), release(139)];
    phone = FakePhoneUpdates(build: 139);
    clock = MovingClock(0);
    download = Completer();
  });

  AppUpdater updater() => AppUpdater(
    client: server.client,
    phone: phone,
    clock: clock,
    fetchApk: (release, onProgress) {
      onProgress(0.42);
      return download.future;
    },
  );

  test('offers a newer build', () async {
    final u = updater();
    await u.start();
    expect(u.step, UpdateStep.available);
    expect(u.release?.build, 140);
    expect(u.showOnToday, isTrue);
  });

  test('the newest build has nothing to offer', () async {
    phone.build = 140;
    final u = updater();
    await u.start();
    expect(u.step, UpdateStep.none);
    expect(u.lastCheck, UpdateCheck.done);
    expect(u.showOnToday, isFalse);
  });

  test('a build that does not update itself never asks GitHub', () async {
    phone.build = null;
    final u = updater();
    await u.start();
    u.resumed();
    await u.check();
    expect(u.step, UpdateStep.off);
    expect(server.requests, isEmpty);
  });

  test('coming back asks again only after 10 minutes', () async {
    final u = updater();
    await u.start();
    clock.at += 9 * minuteMs;
    u.resumed();
    expect(server.requests, hasLength(1));
    clock.at += minuteMs;
    u.resumed();
    await pumpEventQueue();
    expect(server.requests, hasLength(2));
  });

  test('no signal: nothing offered, and the next return tries again', () async {
    server.offline = true;
    final u = updater();
    await u.start();
    expect(u.step, UpdateStep.none);
    expect(u.lastCheck, UpdateCheck.failed);
    server.offline = false;
    u.resumed();
    await pumpEventQueue();
    expect(u.step, UpdateStep.available);
  });

  test('a tap downloads, then opens the installer; again on Install', () async {
    final u = updater();
    await u.start();
    final done = u.update();
    expect(u.step, UpdateStep.downloading);
    expect(u.progress, 0.42);
    // A second tap while it runs does nothing.
    await u.update();
    download.complete('/updates/ankr-140.apk');
    await done;
    expect(u.step, UpdateStep.ready);
    await u.update();
    expect(phone.opened, ['/updates/ankr-140.apk', '/updates/ankr-140.apk']);
  });

  test('a failed download can be tried again', () async {
    final u = updater();
    await u.start();
    final first = u.update();
    download.completeError(Exception('cut off'));
    await first;
    expect(u.step, UpdateStep.failed);
    expect(phone.opened, isEmpty);
    download = Completer()..complete('/a.apk');
    await u.update();
    expect(u.step, UpdateStep.ready);
  });

  test('closing hides this build on Today, not the next one', () async {
    final u = updater();
    await u.start();
    u.hide();
    expect(u.showOnToday, isFalse);
    server.routes[releasesPath] = [release(141), release(140)];
    await u.check();
    expect(u.showOnToday, isTrue);
  });
}
