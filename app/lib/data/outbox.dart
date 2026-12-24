// The outbox (ADR 0010): a log is saved on the phone first and sent when there is signal. Every
// request carries ids made on the phone and the server's PUTs are repeat-safe, so a retry after a
// lost answer never makes a second meal. Requests go in the order they were saved (an entry
// before its photos) and leave the outbox only once the server confirms them.
//
// Plain Dart behind two interfaces, a store and a transport, so order, retry and refusals are
// unit-tested without SQLite or a network.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/routines.dart';
import '../core/types.dart';
import 'api.dart';
import 'models.dart' show DayRun;

/// One request still to send.
sealed class OutboxItem {
  const OutboxItem({
    this.seq = 0,
    this.createdAt = 0,
    this.attempts = 0,
    this.lastError,
    this.stuck = false,
  });

  /// Its place in the line, given by the store.
  final int seq;
  final int createdAt;
  final int attempts;

  /// The last failure, for the Developer log.
  final String? lastError;

  /// The server refused it for good: kept, so nothing is lost, but no longer sent.
  final bool stuck;
}

/// `PUT /api/entries/{id}`.
final class EntryItem extends OutboxItem {
  const EntryItem({
    required this.entryId,
    required this.startedAt,
    required this.tz,
    this.note,
    super.seq,
    super.createdAt,
    super.attempts,
    super.lastError,
    super.stuck,
  });

  final String entryId;
  final int startedAt;
  final String tz;
  final String? note;
}

/// `PUT /api/entries/{entryId}/photos/{photoId}`, with the prepared JPEG.
final class PhotoItem extends OutboxItem {
  const PhotoItem({
    required this.entryId,
    required this.photoId,
    required this.takenAt,
    required this.jpeg,
    super.seq,
    super.createdAt,
    super.attempts,
    super.lastError,
    super.stuck,
  });

  final String entryId;
  final String photoId;
  final int takenAt;
  final Uint8List jpeg;
}

/// `PUT /api/entries/{entryId}/note`: a note changed after saving (ADR 0040).
final class NoteItem extends OutboxItem {
  const NoteItem({
    required this.entryId,
    required this.note,
    super.seq,
    super.createdAt,
    super.attempts,
    super.lastError,
    super.stuck,
  });

  final String entryId;

  /// Null takes the note away.
  final String? note;
}

/// `DELETE /api/entries/{entryId}`: a log and its photos, for good (ADR 0040).
final class DeleteEntryItem extends OutboxItem {
  const DeleteEntryItem({
    required this.entryId,
    super.seq,
    super.createdAt,
    super.attempts,
    super.lastError,
    super.stuck,
  });

  final String entryId;
}

/// `POST /api/days/{day}/close` (Going to bed; closing twice keeps the first close).
final class CloseDayItem extends OutboxItem {
  const CloseDayItem({
    required this.day,
    super.seq,
    super.createdAt,
    super.attempts,
    super.lastError,
    super.stuck,
  });

  final String day;
}

/// `PUT /api/routines`: the wake alarm and commitments as saved in Settings (ADR 0031). The newest
/// one waiting is what the phone plans its alarms from.
final class RoutinesItem extends OutboxItem {
  const RoutinesItem({
    required this.routines,
    super.seq,
    super.createdAt,
    super.attempts,
    super.lastError,
    super.stuck,
  });

  final Routines routines;
}

/// `PUT /api/runs/{runId}`: one alarm's morning as it stands (ADR 0031). Sent again whenever it
/// changes; the server keeps the newest `updatedAt`.
final class RunItem extends OutboxItem {
  const RunItem({
    required this.runId,
    required this.day,
    required this.updatedAt,
    required this.body,
    super.seq,
    super.createdAt,
    super.attempts,
    super.lastError,
    super.stuck,
  });

  final String runId;
  final String day;
  final int updatedAt;

  /// The run's JSON (`RunBody` in src/core/routines.ts).
  final Map<String, Object?> body;

  DayRun get run =>
      DayRun(id: runId, day: day, updatedAt: updatedAt, body: body);
}

/// Where the outbox lives (SQLite on the phone, memory in tests).
abstract interface class OutboxStore {
  /// Adds [items] together (all or none) at the end of the line.
  Future<void> addAll(List<OutboxItem> items);

  /// Every item, in order.
  Future<List<OutboxItem>> list();
  Future<void> remove(int seq);
  Future<void> noteFailure(int seq, String error, {required bool stuck});

  /// Delete account only: what is left would belong to nobody.
  Future<void> clear();
}

/// The requests the outbox sends; [AnkrApi] is the real one.
abstract interface class OutboxTransport {
  Future<void> putEntry(
    String id, {
    required int startedAt,
    required String tz,
    String? note,
  });
  Future<void> putPhoto(
    String entryId,
    String photoId, {
    required int takenAt,
    required Uint8List jpeg,
  });
  Future<void> putNote(String entryId, String? note);
  Future<void> deleteEntry(String id);
  Future<void> closeDay(String day);
  Future<void> putRoutines(Routines routines);
  Future<void> putRun(
    String id, {
    required String day,
    required int updatedAt,
    required Map<String, Object?> body,
  });
}

/// A photo the person took, ready to save.
typedef NewPhoto = ({int takenAt, Uint8List jpeg});

/// Waits after the 1st, 2nd, 3rd and later failures in a row.
const defaultRetryDelays = [
  Duration(seconds: 5),
  Duration(seconds: 15),
  Duration(minutes: 1),
  Duration(minutes: 5),
];

class Outbox extends ChangeNotifier {
  Outbox({
    required this._store,
    required this._transport,
    this._clock = const SystemClock(),
    this.onSent,
    this.retryDelays = defaultRetryDelays,
  });

  final OutboxStore _store;
  final OutboxTransport _transport;
  final Clock _clock;

  /// Called after a send round that delivered something: the server's answers are out of date.
  final void Function()? onSent;
  final List<Duration> retryDelays;

  static const _uuid = Uuid();

  List<OutboxItem> _items = const [];
  Future<void>? _running;
  Future<void>? _queued;
  Timer? _retry;
  int _failuresInARow = 0;

  /// What this outbox sent since the app opened, newest last (at most [keepDelivered]). Screens
  /// keep showing a log from here until the server's answer has it, so it never blinks out
  /// between the send and the refresh. Memory only.
  List<OutboxItem> get delivered => _delivered;
  List<OutboxItem> _delivered = const [];
  static const keepDelivered = 24;

  /// Everything not yet confirmed, in order.
  List<OutboxItem> get items => _items;

  /// A delete that can still be undone: the screens already show the day without it, but it isn't
  /// in the line yet (ADR 0040). Memory only.
  OutboxItem? get held => _held;
  OutboxItem? _held;

  /// What this phone knows that the server's answer may not have yet, oldest first: just sent,
  /// waiting, and the delete that can still be undone. Every screen and planner draws from this.
  List<OutboxItem> get local => [..._delivered, ..._items, ?_held];

  /// How many requests are waiting to send (the "waiting to send" state); stuck ones not counted.
  int get waiting => _items.where((i) => !i.stuck).length;

  /// The entry still on the phone only, if [entryId] is one.
  EntryItem? pendingEntry(String entryId) => _items
      .whereType<EntryItem>()
      .where((e) => e.entryId == entryId)
      .firstOrNull;

  /// Entries not yet on the server, for Today to show at once.
  List<EntryItem> get pendingEntries => _items.whereType<EntryItem>().toList();

  /// Photos of [entryId] not yet on the server, for the screens to show from the phone.
  List<PhotoItem> pendingPhotos(String entryId) =>
      _items.whereType<PhotoItem>().where((p) => p.entryId == entryId).toList();

  /// The newest routines saved on this phone and not yet confirmed (or confirmed since the app
  /// opened, until the server's answer catches up); null when there are none.
  Routines? get latestRoutines =>
      local.whereType<RoutinesItem>().lastOrNull?.routines;

  /// Reads what the phone kept. Call once at open; sending starts with [flush].
  Future<void> restore() async {
    _items = await _store.list();
    notifyListeners();
  }

  /// Saves a new log with its photos; answers the entry's id. Sending starts at once.
  Future<String> saveLog({
    required int startedAt,
    required String tz,
    String? note,
    List<NewPhoto> photos = const [],
  }) async {
    final entryId = _uuid.v4();
    final now = _clock.now();
    await _add([
      EntryItem(
        entryId: entryId,
        startedAt: startedAt,
        tz: tz,
        note: note,
        createdAt: now,
      ),
      for (final photo in photos)
        PhotoItem(
          entryId: entryId,
          photoId: _uuid.v4(),
          takenAt: photo.takenAt,
          jpeg: photo.jpeg,
          createdAt: now,
        ),
    ]);
    return entryId;
  }

  /// Adds photos to an entry already saved (joining the last entry, ADR 0011).
  Future<void> addPhotos(String entryId, List<NewPhoto> photos) {
    final now = _clock.now();
    return _add([
      for (final photo in photos)
        PhotoItem(
          entryId: entryId,
          photoId: _uuid.v4(),
          takenAt: photo.takenAt,
          jpeg: photo.jpeg,
          createdAt: now,
        ),
    ]);
  }

  /// Replaces the note of an entry already saved (ADR 0040). A change still waiting is replaced.
  Future<void> saveNote(String entryId, String? note) async {
    await _drop((i) => i is NoteItem && i.entryId == entryId && !i.stuck);
    await _add([
      NoteItem(entryId: entryId, note: note, createdAt: _clock.now()),
    ]);
  }

  /// Takes a log off the screens at once, but keeps the delete back until [releaseHeld], so
  /// [undoHeld] can bring it back. One delete at a time: an earlier one goes out first.
  Future<void> holdDeleteEntry(String entryId) =>
      _hold(DeleteEntryItem(entryId: entryId, createdAt: _clock.now()));

  /// The same for one alarm's morning, such as a gym that never was.
  Future<void> holdDeleteRun(DayRun run) {
    final now = _clock.now();
    final gone = run.asDeleted(now);
    return _hold(
      RunItem(
        runId: gone.id,
        day: gone.day,
        updatedAt: gone.updatedAt,
        body: gone.body,
        createdAt: now,
      ),
    );
  }

  Future<void> _hold(OutboxItem item) async {
    await releaseHeld();
    _held = item;
    notifyListeners();
  }

  /// Undo: the held delete never happened.
  void undoHeld() {
    if (_held == null || _releasing != null) return;
    _held = null;
    notifyListeners();
  }

  /// Sends the held delete, if any: from here on it can't be undone. What was still waiting to
  /// send for the same log or run is dropped, so a log deleted offline never leaves the phone.
  Future<void> releaseHeld() =>
      _releasing ??= _release().whenComplete(() => _releasing = null);
  Future<void>? _releasing;

  Future<void> _release() async {
    final item = _held;
    if (item == null) return;
    switch (item) {
      case DeleteEntryItem(:final entryId):
        await _drop((i) => _entryOf(i) == entryId);
      case RunItem(:final runId):
        await _drop((i) => i is RunItem && i.runId == runId);
      default:
    }
    await _store.addAll([item]);
    _items = await _store.list();
    _held = null;
    notifyListeners();
    unawaited(flush());
  }

  /// Takes waiting requests out of the line.
  Future<void> _drop(bool Function(OutboxItem) test) async {
    for (final old in _items.where(test).toList()) {
      await _store.remove(old.seq);
    }
  }

  /// The entry [item] is about, if it is about one.
  static String? _entryOf(OutboxItem item) => switch (item) {
    EntryItem(:final entryId) ||
    PhotoItem(:final entryId) ||
    NoteItem(:final entryId) ||
    DeleteEntryItem(:final entryId) => entryId,
    CloseDayItem() || RoutinesItem() || RunItem() => null,
  };

  /// Going to bed for [day].
  Future<void> closeDay(String day) =>
      _add([CloseDayItem(day: day, createdAt: _clock.now())]);

  /// Saves the wake alarm and commitments (Settings › My rhythm). The phone plans from them at
  /// once; the server gets them when there is signal.
  /// Routines still waiting are replaced, so a run of taps sends only the last.
  Future<void> saveRoutines(Routines routines) async {
    await _drop((i) => i is RoutinesItem && !i.stuck);
    await _add([RoutinesItem(routines: routines, createdAt: _clock.now())]);
  }

  /// Saves one alarm's morning as it stands now. [updatedAt] is this phone's clock when it
  /// changed (now, unless the phone's alarm code says when). An older version of the same run
  /// still waiting is replaced, so a morning of taps sends its latest state, not every step. A run
  /// deleted here stays deleted (ADR 0040).
  Future<void> saveRun({
    required String runId,
    required String day,
    required Map<String, Object?> body,
    int? updatedAt,
  }) async {
    if (local.any((i) => i is RunItem && i.runId == runId && i.run.deleted)) {
      return;
    }
    await _drop((i) => i is RunItem && i.runId == runId && !i.stuck);
    final now = _clock.now();
    await _add([
      RunItem(
        runId: runId,
        day: day,
        updatedAt: updatedAt ?? now,
        body: body,
        createdAt: now,
      ),
    ]);
  }

  Future<void> _add(List<OutboxItem> items) async {
    await _store.addAll(items);
    _items = await _store.list();
    notifyListeners();
    unawaited(flush());
  }

  /// Sends now: after a save, when the app comes back, after signing in. One round at a time; a
  /// call during a round queues one more round (shared by every caller meanwhile), which sends
  /// what was added since.
  Future<void> flush() {
    _retry?.cancel();
    _retry = null;
    final running = _running;
    if (running == null) {
      return _running = _round().whenComplete(() => _running = null);
    }
    return _queued ??= running.then((_) {}, onError: (_) {}).then((_) {
      _queued = null;
      return flush();
    });
  }

  /// Settles once no send round is running or queued.
  Future<void> whenIdle() async {
    while (_running != null || _queued != null) {
      await (_queued ?? _running)!.then((_) {}, onError: (_) {});
    }
  }

  Future<void> _round() async {
    var sent = false;
    final stuckEntries = <String>{};
    try {
      for (final item in List.of(_items)) {
        // Replaced or deleted since this round began.
        if (!_items.any((i) => i.seq == item.seq)) continue;
        if (item.stuck) {
          if (item is EntryItem) stuckEntries.add(item.entryId);
          continue;
        }
        // A photo can't go before its entry: if the entry was refused, keep the photo too.
        if (item is PhotoItem && stuckEntries.contains(item.entryId)) {
          await _fail(item, 'its entry was refused', stuck: true);
          continue;
        }
        try {
          await _send(item);
        } on SignedOutException {
          // Waits for sign-in, which flushes again.
          return;
        } on ApiException catch (error) {
          if (_retryable(error)) {
            await _fail(item, error.toString(), stuck: false);
            _scheduleRetry();
            return;
          }
          await _fail(item, error.toString(), stuck: true);
          if (item is EntryItem) stuckEntries.add(item.entryId);
          continue;
        }
        await _store.remove(item.seq);
        _items = [
          for (final i in _items)
            if (i.seq != item.seq) i,
        ];
        final kept = [..._delivered, item];
        _delivered = kept.length > keepDelivered
            ? kept.sublist(kept.length - keepDelivered)
            : kept;
        _failuresInARow = 0;
        sent = true;
        notifyListeners();
      }
    } finally {
      if (sent) onSent?.call();
    }
  }

  Future<void> _send(OutboxItem item) => switch (item) {
    EntryItem() => _transport.putEntry(
      item.entryId,
      startedAt: item.startedAt,
      tz: item.tz,
      note: item.note,
    ),
    PhotoItem() => _transport.putPhoto(
      item.entryId,
      item.photoId,
      takenAt: item.takenAt,
      jpeg: item.jpeg,
    ),
    NoteItem() => _transport.putNote(item.entryId, item.note),
    DeleteEntryItem() => _transport.deleteEntry(item.entryId),
    CloseDayItem() => _transport.closeDay(item.day),
    RoutinesItem() => _transport.putRoutines(item.routines),
    RunItem() => _transport.putRun(
      item.runId,
      day: item.day,
      updatedAt: item.updatedAt,
      body: item.body,
    ),
  };

  /// No answer, a server error, a timeout or "too many": try again later. Any other refusal
  /// (a 400 or 404) would be refused again.
  static bool _retryable(ApiException error) =>
      error.offline ||
      error.status >= 500 ||
      error.status == 408 ||
      error.status == 429;

  Future<void> _fail(
    OutboxItem item,
    String error, {
    required bool stuck,
  }) async {
    await _store.noteFailure(item.seq, error, stuck: stuck);
    _items = await _store.list();
    notifyListeners();
  }

  void _scheduleRetry() {
    _failuresInARow += 1;
    final wait =
        retryDelays[(_failuresInARow - 1).clamp(0, retryDelays.length - 1)];
    _retry?.cancel();
    _retry = Timer(wait, () => unawaited(flush()));
  }

  /// Delete account: forgets every unsent request.
  Future<void> clear() async {
    _retry?.cancel();
    await _store.clear();
    _items = const [];
    _held = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }
}

/// An item as a row of the `outbox` table (./database.dart); [OutboxStore]s keep rows, so the
/// memory store in tests reads and writes exactly what SQLite does.
Map<String, Object?> outboxRow(OutboxItem item) => {
  'created_at': item.createdAt,
  ...switch (item) {
    EntryItem() => {
      'kind': 'entry',
      'entry_id': item.entryId,
      'started_at': item.startedAt,
      'tz': item.tz,
      'note': item.note,
    },
    PhotoItem() => {
      'kind': 'photo',
      'entry_id': item.entryId,
      'photo_id': item.photoId,
      'taken_at': item.takenAt,
      'jpeg': item.jpeg,
    },
    NoteItem() => {'kind': 'note', 'entry_id': item.entryId, 'note': item.note},
    DeleteEntryItem() => {'kind': 'delete', 'entry_id': item.entryId},
    CloseDayItem() => {'kind': 'close', 'day': item.day},
    RoutinesItem() => {
      'kind': 'routines',
      'json': jsonEncode(item.routines.toJson()),
    },
    RunItem() => {
      'kind': 'run',
      'entry_id': item.runId,
      'day': item.day,
      'started_at': item.updatedAt,
      'json': jsonEncode(item.body),
    },
  },
};

/// The item a row of the `outbox` table holds.
OutboxItem outboxItem(Map<String, Object?> row) {
  final seq = row['seq']! as int;
  final createdAt = row['created_at']! as int;
  final attempts = row['attempts'] as int? ?? 0;
  final lastError = row['last_error'] as String?;
  final stuck = (row['stuck'] as int? ?? 0) != 0;
  return switch (row['kind']) {
    'entry' => EntryItem(
      entryId: row['entry_id']! as String,
      startedAt: row['started_at']! as int,
      tz: row['tz']! as String,
      note: row['note'] as String?,
      seq: seq,
      createdAt: createdAt,
      attempts: attempts,
      lastError: lastError,
      stuck: stuck,
    ),
    'photo' => PhotoItem(
      entryId: row['entry_id']! as String,
      photoId: row['photo_id']! as String,
      takenAt: row['taken_at']! as int,
      jpeg: row['jpeg']! as Uint8List,
      seq: seq,
      createdAt: createdAt,
      attempts: attempts,
      lastError: lastError,
      stuck: stuck,
    ),
    'note' => NoteItem(
      entryId: row['entry_id']! as String,
      note: row['note'] as String?,
      seq: seq,
      createdAt: createdAt,
      attempts: attempts,
      lastError: lastError,
      stuck: stuck,
    ),
    'delete' => DeleteEntryItem(
      entryId: row['entry_id']! as String,
      seq: seq,
      createdAt: createdAt,
      attempts: attempts,
      lastError: lastError,
      stuck: stuck,
    ),
    'close' => CloseDayItem(
      day: row['day']! as String,
      seq: seq,
      createdAt: createdAt,
      attempts: attempts,
      lastError: lastError,
      stuck: stuck,
    ),
    'routines' => RoutinesItem(
      routines: routinesFrom(jsonDecode(row['json']! as String)),
      seq: seq,
      createdAt: createdAt,
      attempts: attempts,
      lastError: lastError,
      stuck: stuck,
    ),
    'run' => RunItem(
      runId: row['entry_id']! as String,
      day: row['day']! as String,
      updatedAt: row['started_at']! as int,
      body: (jsonDecode(row['json']! as String) as Map).cast<String, Object?>(),
      seq: seq,
      createdAt: createdAt,
      attempts: attempts,
      lastError: lastError,
      stuck: stuck,
    ),
    final kind => throw StateError('unknown outbox kind $kind'),
  };
}

/// The outbox in memory, as rows, for tests.
class MemoryOutboxStore implements OutboxStore {
  final _rows = <Map<String, Object?>>[];
  int _next = 1;

  @override
  Future<void> addAll(List<OutboxItem> items) async {
    for (final item in items) {
      _rows.add({
        ...outboxRow(item),
        'seq': _next++,
        'attempts': 0,
        'stuck': 0,
      });
    }
  }

  @override
  Future<List<OutboxItem>> list() async => [
    for (final r in _rows) outboxItem(r),
  ];

  @override
  Future<void> remove(int seq) async =>
      _rows.removeWhere((r) => r['seq'] == seq);

  @override
  Future<void> noteFailure(int seq, String error, {required bool stuck}) async {
    for (final r in _rows.where((r) => r['seq'] == seq)) {
      r['attempts'] = (r['attempts']! as int) + 1;
      r['last_error'] = error;
      r['stuck'] = stuck ? 1 : 0;
    }
  }

  @override
  Future<void> clear() async => _rows.clear();
}
