// The app's memory of what the server last answered (ADR 0023, ADR 0029): one entry per request,
// shared by every screen, so a screen draws at once from what is known and refreshes quietly
// behind it (stale-while-revalidate). The Dart twin of the web app's src/app/data-cache.ts.
//
// Unlike the web, the answers are also kept on the phone ([AnswerStore]): opening the app draws
// the last known Today straight away, with or without signal, and refreshes it when it can.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/types.dart';

/// A request the cache can answer: its key, how to ask the server, and how to read the answer.
class Query<T> {
  const Query({required this.key, required this.fetch, required this.decode});

  final String key;

  /// Asks the server; answers the JSON as decoded by `jsonDecode`.
  final Future<Object?> Function() fetch;
  final T Function(Object? json) decode;
}

/// What is known for one query. Immutable: every change makes a new entry.
class CacheEntry<T> {
  const CacheEntry({
    this.data,
    this.error,
    this.fetchedAt,
    this.fetching = false,
    this.stale = false,
  });

  /// The last good answer, kept while a refresh is under way or after a refresh fails.
  final T? data;

  /// The last refresh's failure, cleared by the next success.
  final Object? error;

  /// When [data] arrived (ms since epoch).
  final int? fetchedAt;

  /// A request for this key is in flight.
  final bool fetching;

  /// A write made [data] out of date: the next read refreshes it however recent it is.
  final bool stale;

  bool get hasData => fetchedAt != null;
}

/// One answer kept on the phone.
typedef SavedAnswer = ({String json, int fetchedAt});

/// Where answers outlive the app (SQLite on the phone, memory in tests).
abstract interface class AnswerStore {
  Future<Map<String, SavedAnswer>> readAll();
  Future<void> write(String key, SavedAnswer answer);
  Future<void> clear();
}

class MemoryAnswerStore implements AnswerStore {
  final answers = <String, SavedAnswer>{};

  @override
  Future<Map<String, SavedAnswer>> readAll() async => Map.of(answers);

  @override
  Future<void> write(String key, SavedAnswer answer) async =>
      answers[key] = answer;

  @override
  Future<void> clear() async => answers.clear();
}

/// Answers younger than this are not asked again when a screen shows (a swipe, a prefetch).
const freshMs = 30000;

class _Slot {
  _Slot({this.json, this.data, this.fetchedAt});

  /// The answer as JSON text: compared to spot an unchanged answer, and saved on the phone.
  String? json;
  Object? data;
  bool decoded = false;
  Object? error;
  int? fetchedAt;
  bool fetching = false;
  bool stale = false;
  CacheEntry<Object?>? snapshot;
}

class DataCache extends ChangeNotifier {
  DataCache({this._store, this._clock = const SystemClock()});

  final AnswerStore? _store;
  final Clock _clock;
  final _slots = <String, _Slot>{};
  final _inFlight = <String, Future<Object?>>{};

  /// Bumped by [clear], so an answer to a request made before it is dropped.
  int _generation = 0;

  /// Bumped by [invalidateAll], so an answer to a request made before a write stays stale.
  int _writes = 0;

  /// Reads the answers kept on the phone. Call once at open, before the first screen draws.
  Future<void> restore() async {
    final store = _store;
    if (store == null) return;
    final saved = await store.readAll();
    for (final MapEntry(:key, :value) in saved.entries) {
      _slots.putIfAbsent(
        key,
        () => _Slot(json: value.json, fetchedAt: value.fetchedAt),
      );
    }
    notifyListeners();
  }

  /// What is known for [query]. The same object until the entry changes.
  CacheEntry<T> peek<T>(Query<T> query) {
    final slot = _slots[query.key];
    if (slot == null) return CacheEntry<T>();
    if (!slot.decoded && slot.json != null) {
      try {
        slot.data = query.decode(jsonDecode(slot.json!));
      } on Object {
        // A kept answer from an older app version that no longer reads: forget it, ask again.
        slot
          ..json = null
          ..data = null
          ..fetchedAt = null;
      }
      slot.decoded = true;
      slot.snapshot = null;
    }
    final held = slot.snapshot;
    if (held is CacheEntry<T>) return held;
    final entry = CacheEntry<T>(
      data: slot.data as T?,
      error: slot.error,
      fetchedAt: slot.fetchedAt,
      fetching: slot.fetching,
      stale: slot.stale,
    );
    slot.snapshot = entry;
    return entry;
  }

  /// Whether [query] should be asked: never asked, marked stale, or older than [freshMs]. Not
  /// while a request is in flight, and not after a failure until something marks it stale.
  bool needsLoad(Query<Object?> query) {
    final slot = _slots[query.key];
    if (slot == null) return true;
    if (slot.fetching) return false;
    if (slot.stale) return true;
    if (slot.error != null) return false;
    final fetchedAt = slot.fetchedAt;
    if (fetchedAt == null) return true;
    return _clock.now() - fetchedAt >= freshMs;
  }

  /// Asks the server, or joins the request already in flight for this key. The answer replaces
  /// the entry's data and is kept on the phone; an answer equal to the one held keeps the old
  /// object, so screens don't rebuild for nothing. A failure keeps the old data.
  Future<T> load<T>(Query<T> query) async {
    final running = _inFlight[query.key];
    if (running != null) return await running as T;
    final generation = _generation;
    final writes = _writes;
    final slot = _slots.putIfAbsent(query.key, _Slot.new);
    slot
      ..fetching = true
      ..snapshot = null;
    notifyListeners();

    late final Future<Object?> request;
    // The request leaves the in-flight list BEFORE its answer is announced, so a screen that
    // reloads from inside the announcement starts a new request (web PR 61).
    void done() {
      if (identical(_inFlight[query.key], request)) _inFlight.remove(query.key);
    }

    request = () async {
      try {
        final raw = await query.fetch();
        done();
        final json = jsonEncode(raw);
        final data = query.decode(raw);
        if (generation == _generation) {
          final same = slot.json == json && slot.decoded && slot.error == null;
          final now = _clock.now();
          slot
            ..data = same ? slot.data : data
            ..json = json
            ..decoded = true
            ..error = null
            ..fetchedAt = now
            ..fetching = false
            ..stale = writes != _writes
            ..snapshot = null;
          notifyListeners();
          unawaited(_save(query.key, (json: json, fetchedAt: now)));
          return same ? slot.data : data;
        }
        return data;
      } catch (error) {
        done();
        if (generation == _generation) {
          // Not stale any more, unless a write came in meanwhile: a failure waits for the next
          // write or refresh, rather than asking again on every frame.
          slot
            ..error = error
            ..fetching = false
            ..stale = writes != _writes
            ..snapshot = null;
          notifyListeners();
        }
        rethrow;
      }
    }();
    _inFlight[query.key] = request;
    return await request as T;
  }

  Future<void> _save(String key, SavedAnswer answer) async {
    try {
      await _store?.write(key, answer);
    } on Object {
      // The phone's copy is a convenience: the screen already has the answer.
    }
  }

  /// Loads [query] only if [needsLoad] says so (for prefetching). Failures are left for screens.
  void prefetch(Query<Object?> query) {
    if (needsLoad(query)) load(query).ignore();
  }

  /// After a write (a new log, a closed day): every entry is out of date. Data stays on screen;
  /// screens that show it refresh it.
  void invalidateAll() {
    _writes += 1;
    for (final slot in _slots.values) {
      if (!slot.stale) {
        slot
          ..stale = true
          ..snapshot = null;
      }
    }
    notifyListeners();
  }

  /// Settles once no request is in flight, including ones that start while it waits.
  Future<void> whenIdle() async {
    while (_inFlight.isNotEmpty) {
      await Future.wait([
        for (final r in _inFlight.values) r.then((_) {}, onError: (_) {}),
      ]);
    }
  }

  /// Forgets everything, on the phone too (signed out), and ignores answers still on their way.
  Future<void> clear() async {
    _generation += 1;
    _slots.clear();
    _inFlight.clear();
    notifyListeners();
    await _store?.clear();
  }
}
