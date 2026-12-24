// Unit seam: Outbox order, retry and refusals, with a memory store (the same rows SQLite keeps), a
// fake transport and fake time (no network, no SQLite, no real timers).

import 'dart:typed_data';

import 'package:ankr/core/routines.dart';
import 'package:ankr/core/types.dart';
import 'package:ankr/data/api.dart';
import 'package:ankr/data/models.dart' show DayRun;
import 'package:ankr/data/outbox.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

/// The server: records each request; [failures] answers the next requests with errors first.
class _Server implements OutboxTransport {
  final sent = <String>[];
  final failures = <Exception>[];
  final refuse = <String>{};

  Future<void> _answer(String request) async {
    if (failures.isNotEmpty) throw failures.removeAt(0);
    if (refuse.any(request.contains)) throw const ApiException(400);
    sent.add(request);
  }

  @override
  Future<void> putEntry(
    String id, {
    required int startedAt,
    required String tz,
    String? note,
  }) => _answer('entry $id $tz');

  @override
  Future<void> putPhoto(
    String entryId,
    String photoId, {
    required int takenAt,
    required Uint8List jpeg,
  }) => _answer('photo $entryId $takenAt');

  @override
  Future<void> putNote(String entryId, String? note) =>
      _answer('note $entryId $note');

  @override
  Future<void> deleteEntry(String id) => _answer('delete $id');

  @override
  Future<void> closeDay(String day) => _answer('close $day');

  @override
  Future<void> putRoutines(Routines routines) =>
      _answer('routines wake ${routines.wake.minutes}');

  @override
  Future<void> putRun(
    String id, {
    required String day,
    required int updatedAt,
    required Map<String, Object?> body,
  }) => _answer(
    'run $id $day $updatedAt ${body['kind']}'
    '${body['deleted'] == true ? ' deleted' : ''}',
  );
}

final _jpeg = Uint8List.fromList([0xff, 0xd8]);
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

void main() {
  late MemoryOutboxStore store;
  late _Server server;
  late Outbox outbox;
  late int refreshes;

  setUp(() {
    store = MemoryOutboxStore();
    server = _Server();
    refreshes = 0;
    outbox = Outbox(
      store: store,
      transport: server,
      clock: const FixedClock(1000),
      onSent: () => refreshes++,
    );
  });

  test(
    'a log goes out entry first, then its photos, and leaves the outbox',
    () async {
      final id = await outbox.saveLog(
        startedAt: 5,
        tz: 'UTC',
        photos: [(takenAt: 1, jpeg: _jpeg), (takenAt: 2, jpeg: _jpeg)],
      );
      await outbox.whenIdle();
      expect(id, matches(_uuid));
      expect(server.sent, ['entry $id UTC', 'photo $id 1', 'photo $id 2']);
      expect(outbox.items, isEmpty);
      expect(await store.list(), isEmpty);
      expect(refreshes, greaterThan(0));
    },
  );

  test('offline: the log waits on the phone, shows as pending, and retries with backoff', () {
    fakeAsync((time) {
      server.failures.addAll([const ApiException(0), const ApiException(503)]);
      late String id;
      outbox.saveLog(startedAt: 5, tz: 'UTC').then((v) => id = v);
      time.flushMicrotasks();
      expect(outbox.waiting, 1);
      expect(outbox.pendingEntry(id)?.startedAt, 5);
      expect(outbox.items.single.attempts, 1);

      time.elapse(const Duration(seconds: 5));
      expect(outbox.items.single.attempts, 2);
      expect(server.sent, isEmpty);

      time.elapse(const Duration(seconds: 14));
      expect(server.sent, isEmpty, reason: 'second wait is 15 s');
      time.elapse(const Duration(seconds: 1));
      expect(server.sent, ['entry $id UTC']);
      expect(outbox.waiting, 0);
    });
  });

  test(
    'a failure stops the round, so photos never go before their entry',
    () async {
      server.failures.add(const ApiException(0));
      final id = await outbox.saveLog(
        startedAt: 5,
        tz: 'UTC',
        photos: [(takenAt: 1, jpeg: _jpeg)],
      );
      await outbox.whenIdle();
      expect(server.sent, isEmpty);
      expect(outbox.waiting, 2);
      await outbox.flush();
      expect(server.sent, ['entry $id UTC', 'photo $id 1']);
    },
  );

  test(
    'signed out: waits without retrying, and sends after the next flush',
    () async {
      server.failures.add(const SignedOutException());
      await outbox.closeDay('2026-12-18');
      await outbox.whenIdle();
      expect(outbox.waiting, 1);
      expect(outbox.items.single.attempts, 0);
      await outbox.flush();
      expect(server.sent, ['close 2026-12-18']);
    },
  );

  test(
    'a refused entry is kept as stuck with its photos, and the line moves on',
    () async {
      server.refuse.add('Nowhere/Bad');
      await outbox.saveLog(
        startedAt: 5,
        tz: 'Nowhere/Bad',
        photos: [(takenAt: 1, jpeg: _jpeg)],
      );
      await outbox.closeDay('2026-12-18');
      await outbox.whenIdle();
      expect(server.sent, ['close 2026-12-18']);
      expect(outbox.items.map((i) => i.stuck), [true, true]);
      expect(outbox.waiting, 0);
      expect(outbox.items.first.lastError, 'ApiException(400)');
    },
  );

  test('saves made back to back are each sent once, in order', () async {
    final first = outbox.saveLog(startedAt: 1, tz: 'UTC');
    final second = outbox.saveLog(startedAt: 2, tz: 'UTC');
    final ids = [await first, await second];
    await outbox.whenIdle();
    expect(server.sent, ['entry ${ids[0]} UTC', 'entry ${ids[1]} UTC']);
  });

  test('restore reads what the phone kept; clear forgets it', () async {
    await store.addAll([const CloseDayItem(day: '2026-12-17', createdAt: 1)]);
    await outbox.restore();
    expect(outbox.waiting, 1);
    await outbox.clear();
    expect(outbox.items, isEmpty);
    expect(await store.list(), isEmpty);
  });

  test('routines and alarm runs go out in order; only the newest routines are sent', () async {
    final earlier = defaultRoutines.copyWith(
      wake: defaultRoutines.wake.copyWith(minutes: 420),
    );
    final later = defaultRoutines.copyWith(
      wake: defaultRoutines.wake.copyWith(minutes: 435),
    );
    expect(outbox.latestRoutines, isNull);
    server.failures.add(const ApiException(0));
    await outbox.saveRoutines(earlier);
    await outbox.saveRoutines(later);
    expect(outbox.latestRoutines?.wake.minutes, 435, reason: 'before any send');
    await outbox.saveRun(
      runId: 'r1',
      day: '2026-12-21',
      body: {'kind': 'wake'},
    );
    await outbox.flush();
    await outbox.whenIdle();
    expect(server.sent, [
      'routines wake 435',
      'run r1 2026-12-21 1000 wake',
    ], reason: 'routines still waiting are replaced by newer ones');
    expect(outbox.items, isEmpty);
    expect(outbox.latestRoutines?.wake.minutes, 435, reason: 'kept once sent');
  });

  test(
    'a changed note goes after its log; only the newest change is sent',
    () async {
      server.failures.addAll(List.filled(3, const ApiException(0)));
      final id = await outbox.saveLog(startedAt: 5, tz: 'UTC', note: 'Soup');
      await outbox.saveNote(id, 'Soup and');
      await outbox.saveNote(id, null);
      await outbox.whenIdle();
      server.failures.clear();
      await outbox.flush();
      await outbox.whenIdle();
      expect(server.sent, ['entry $id UTC', 'note $id null']);
    },
  );

  test('a held delete is known at once but only sent once released', () async {
    await outbox.holdDeleteEntry('e1');
    await outbox.whenIdle();
    expect(outbox.local.single, isA<DeleteEntryItem>());
    expect(outbox.items, isEmpty);
    outbox.undoHeld();
    expect(outbox.local, isEmpty);

    await outbox.holdDeleteEntry('e1');
    // Released twice at once (the timer, and leaving the app): sent once.
    await Future.wait([outbox.releaseHeld(), outbox.releaseHeld()]);
    await outbox.whenIdle();
    expect(server.sent, ['delete e1']);
    expect(outbox.held, isNull);
  });

  test('a second delete sends the first', () async {
    await outbox.holdDeleteEntry('e1');
    await outbox.holdDeleteEntry('e2');
    await outbox.whenIdle();
    expect(server.sent, ['delete e1']);
    expect((outbox.held! as DeleteEntryItem).entryId, 'e2');
  });

  test(
    'deleting a log still waiting keeps it and its photos on the phone',
    () async {
      server.failures.addAll(List.filled(3, const ApiException(0)));
      final id = await outbox.saveLog(
        startedAt: 5,
        tz: 'UTC',
        photos: [(takenAt: 1, jpeg: _jpeg)],
      );
      final other = await outbox.saveLog(startedAt: 6, tz: 'UTC');
      await outbox.holdDeleteEntry(id);
      await outbox.releaseHeld();
      await outbox.whenIdle();
      server.failures.clear();
      await outbox.flush();
      await outbox.whenIdle();
      // The delete still goes: the server may have the log from a request whose answer was lost.
      expect(server.sent, ['entry $other UTC', 'delete $id']);
    },
  );

  test(
    'a deleted run is sent as its mark, and later copies are ignored',
    () async {
      const gym = DayRun(
        id: 'r1',
        day: '2026-12-21',
        updatedAt: 5,
        body: {'kind': 'commitment', 'commitmentId': 'gym', 'arrivedAt': 4},
      );
      await outbox.holdDeleteRun(gym);
      expect((outbox.held! as RunItem).body, {
        'kind': 'commitment',
        'commitmentId': 'gym',
        'deleted': true,
      });
      await outbox.saveRun(
        runId: 'r1',
        day: gym.day,
        body: gym.body,
        updatedAt: 9000,
      );
      await outbox.releaseHeld();
      await outbox.whenIdle();
      await outbox.saveRun(
        runId: 'r1',
        day: gym.day,
        body: gym.body,
        updatedAt: 9001,
      );
      await outbox.whenIdle();
      expect(server.sent, ['run r1 2026-12-21 1000 commitment deleted']);
    },
  );
}
