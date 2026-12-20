// Unit seam: DataCache with a fake clock, fake fetches and a memory store (no widgets, no SQLite).

import 'dart:async';
import 'dart:convert';

import 'package:ankr/core/types.dart';
import 'package:ankr/data/data_cache.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock implements Clock {
  _Clock(this.at);

  int at;

  @override
  int now() => at;
}

/// A query whose answers come from [answers], one per fetch.
class _Server {
  final answers = <Object?>[];
  int asked = 0;
  Completer<Object?>? hold;

  Query<Map<String, dynamic>> query(String key) => Query(
    key: key,
    fetch: () async {
      asked++;
      if (hold != null) return hold!.future;
      final next = answers.removeAt(0);
      if (next is Exception) throw next;
      return next;
    },
    decode: (json) => json! as Map<String, dynamic>,
  );
}

void main() {
  late _Clock clock;
  late MemoryAnswerStore store;
  late DataCache cache;
  late _Server server;

  setUp(() {
    clock = _Clock(1000000);
    store = MemoryAnswerStore();
    cache = DataCache(store: store, clock: clock);
    server = _Server();
  });

  test('a load keeps the answer, on the phone too', () async {
    server.answers.add({'n': 1});
    final q = server.query('day:2026-12-18');
    expect(cache.needsLoad(q), isTrue);
    expect(await cache.load(q), {'n': 1});
    expect(cache.peek(q).data, {'n': 1});
    expect(cache.peek(q).fetchedAt, 1000000);
    await Future<void>.delayed(Duration.zero);
    expect(store.answers['day:2026-12-18'], (
      json: '{"n":1}',
      fetchedAt: 1000000,
    ));
  });

  test('fresh answers are not asked again; older ones are', () async {
    server.answers.addAll([
      {'n': 1},
      {'n': 2},
    ]);
    final q = server.query('settings');
    await cache.load(q);
    clock.at += freshMs - 1;
    expect(cache.needsLoad(q), isFalse);
    clock.at += 1;
    expect(cache.needsLoad(q), isTrue);
  });

  test(
    'restore draws the kept answer at once and still refreshes it',
    () async {
      store.answers['settings'] = (json: jsonEncode({'n': 7}), fetchedAt: 1);
      await cache.restore();
      final q = server.query('settings');
      expect(cache.peek(q).data, {'n': 7});
      expect(cache.needsLoad(q), isTrue);
      expect(server.asked, 0);
    },
  );

  test(
    'a kept answer that no longer reads is forgotten and asked again',
    () async {
      store.answers['settings'] = (json: '[1,2]', fetchedAt: clock.at);
      await cache.restore();
      final q = server.query('settings');
      expect(cache.peek(q).data, isNull);
      expect(cache.needsLoad(q), isTrue);
    },
  );

  test('an unchanged answer keeps the same object and entry', () async {
    server.answers.addAll([
      {'n': 1},
      {'n': 1},
    ]);
    final q = server.query('settings');
    final first = await cache.load(q);
    final entryBefore = cache.peek(q);
    expect(identical(cache.peek(q), entryBefore), isTrue);
    final second = await cache.load(q);
    expect(identical(first, second), isTrue);
    expect(identical(cache.peek(q).data, first), isTrue);
  });

  test(
    'a failure keeps the old data, records the error and does not loop',
    () async {
      server.answers.addAll([
        {'n': 1},
        Exception('offline'),
      ]);
      final q = server.query('settings');
      await cache.load(q);
      clock.at += freshMs;
      await expectLater(cache.load(q), throwsException);
      expect(cache.peek(q).data, {'n': 1});
      expect(cache.peek(q).error, isNotNull);
      expect(cache.needsLoad(q), isFalse);
      cache.invalidateAll();
      expect(cache.needsLoad(q), isTrue);
    },
  );

  test('loads of one key in flight share one request', () async {
    server.hold = Completer();
    final q = server.query('settings');
    final a = cache.load(q);
    final b = cache.load(q);
    expect(cache.peek(q).fetching, isTrue);
    server.hold!.complete({'n': 1});
    expect(await a, {'n': 1});
    expect(await b, {'n': 1});
    expect(server.asked, 1);
  });

  test(
    'a failure after a write waits for the next write, not every frame',
    () async {
      final q = server.query('runs:2026-12-14');
      server.answers.addAll([
        {'n': 1},
        Exception('no signal'),
      ]);
      await cache.load(q);
      cache.invalidateAll();
      expect(cache.needsLoad(q), isTrue);
      await expectLater(cache.load(q), throwsException);
      expect(cache.needsLoad(q), isFalse);
      cache.invalidateAll();
      expect(cache.needsLoad(q), isTrue);
    },
  );

  test('a write during a request leaves its answer stale', () async {
    server.hold = Completer();
    final q = server.query('day:2026-12-18');
    final pending = cache.load(q);
    cache.invalidateAll();
    server.hold!.complete({'n': 1});
    await pending;
    expect(cache.peek(q).stale, isTrue);
    expect(cache.needsLoad(q), isTrue);
  });

  test('clear forgets everything, drops answers on their way and empties the phone copy', () async {
    server.answers.add({'n': 1});
    final q = server.query('settings');
    await cache.load(q);
    await Future<void>.delayed(Duration.zero);
    server.hold = Completer();
    final onItsWay = cache.load(server.query('account'));
    await cache.clear();
    server.hold!.complete({'email': 'x'});
    await onItsWay;
    expect(cache.peek(q).hasData, isFalse);
    expect(cache.peek(server.query('account')).hasData, isFalse);
    expect(store.answers, isEmpty);
  });

  test('whenIdle settles after every request, failures too', () async {
    server.answers.add(Exception('offline'));
    cache.prefetch(server.query('settings'));
    await cache.whenIdle();
    expect(cache.peek(server.query('settings')).fetching, isFalse);
  });
}
