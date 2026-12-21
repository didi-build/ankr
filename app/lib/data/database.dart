// The app's SQLite database on the phone (ADR 0029, decision 5). Version 1 keeps the server's last
// answers (the data cache); version 2 adds the outbox of logs not yet on the server (ADR 0010);
// version 3 lets the outbox carry JSON (routines and alarm runs, ADR 0031).

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'data_cache.dart';
import 'outbox.dart';

const _version = 3;

/// Opens (and creates or upgrades) the database. [factory] and [path] are for tests.
Future<Database> openAnkrDatabase({
  DatabaseFactory? factory,
  String? path,
  bool singleInstance = true,
}) async {
  final f = factory ?? databaseFactory;
  final where = path ?? p.join(await f.getDatabasesPath(), 'ankr.db');
  return f.openDatabase(
    where,
    options: OpenDatabaseOptions(
      version: _version,
      onCreate: (db, version) => _upgrade(db, 0, version),
      onUpgrade: _upgrade,
      // An older build opened it (a test build installed over a newer one): keep everything.
      // The version drops to the older one's, so each step below must cope with being run on
      // tables it already made.
      onDowngrade: (db, from, to) async {},
      singleInstance: singleInstance,
    ),
  );
}

/// Opens the database the app can't start without, whatever state its file is in. Didi's phone
/// stuck on the launch screen for good because opening it never finished (2026-12-20). If it
/// fails or takes longer than [wait], the file is moved aside (kept, renamed `.broken-<ms>`) and
/// a fresh one made; the cache refills from the server, and only logs not yet sent stay behind
/// in the old file. If even that fails, this run keeps its data in memory. [note] hears each
/// step, for the Developer log.
Future<Database> openAnkrDatabaseOrFresh({
  DatabaseFactory? factory,
  String? path,
  Duration wait = const Duration(seconds: 8),
  void Function(String)? note,
}) async {
  final f = factory ?? databaseFactory;
  final where =
      path ?? p.join(await f.getDatabasesPath().timeout(wait), 'ankr.db');
  try {
    final db = await openAnkrDatabase(factory: f, path: where).timeout(wait);
    await _recoverSetAside(f, db, where, wait, note);
    return db;
  } on Object catch (error) {
    note?.call('database did not open: $error');
  }
  try {
    final aside = '$where.broken-${DateTime.now().millisecondsSinceEpoch}';
    if (File(where).existsSync()) File(where).renameSync(aside);
    _rename(where, aside);
    note?.call('moved it aside to ${p.basename(aside)}');
    // Not the single instance: the first open may still finish, holding the old file.
    final db = await openAnkrDatabase(
      factory: f,
      path: where,
      singleInstance: false,
    ).timeout(wait);
    note?.call('fresh database open');
    await _recoverSetAside(f, db, where, wait, note);
    return db;
  } on Object catch (error) {
    note?.call('fresh database did not open either: $error; using memory');
  }
  return openAnkrDatabase(factory: f, path: inMemoryDatabasePath);
}

/// Each step brings the database from one version to the next, so any old copy can catch up.
/// Every step can run again on a database that already has it (after an older build lowered the
/// version): Didi's phone stuck on the launch screen on "duplicate column name: json" (2026-12-20).
Future<void> _upgrade(Database db, int from, int to) async {
  if (from < 1) {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS answers (
        key TEXT PRIMARY KEY,
        json TEXT NOT NULL,
        fetched_at INTEGER NOT NULL
      )''');
  }
  if (from < 2) {
    // One row per request still to send, in the order they must go (`seq`). `stuck` marks a
    // request the server refused for good; it stays, so nothing is lost, but no longer blocks.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS outbox (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        entry_id TEXT,
        photo_id TEXT,
        day TEXT,
        started_at INTEGER,
        taken_at INTEGER,
        tz TEXT,
        note TEXT,
        jpeg BLOB,
        created_at INTEGER NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        stuck INTEGER NOT NULL DEFAULT 0
      )''');
  }
  if (from < 3) {
    // The body of a `routines` or `run` request.
    final columns = await db.rawQuery('PRAGMA table_info(outbox)');
    if (!columns.any((c) => c['name'] == 'json')) {
      await db.execute('ALTER TABLE outbox ADD COLUMN json TEXT');
    }
  }
}

/// The data cache's answers, in the `answers` table.
class SqliteAnswerStore implements AnswerStore {
  const SqliteAnswerStore(this._db);

  final Database _db;

  @override
  Future<Map<String, SavedAnswer>> readAll() async {
    final rows = await _db.query('answers');
    return {
      for (final row in rows)
        row['key']! as String: (
          json: row['json']! as String,
          fetchedAt: row['fetched_at']! as int,
        ),
    };
  }

  @override
  Future<void> write(String key, SavedAnswer answer) => _db.insert('answers', {
    'key': key,
    'json': answer.json,
    'fetched_at': answer.fetchedAt,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  @override
  Future<void> clear() => _db.delete('answers');
}

/// The outbox (./outbox.dart), in the `outbox` table.
class SqliteOutboxStore implements OutboxStore {
  const SqliteOutboxStore(this._db);

  final Database _db;

  @override
  Future<void> addAll(List<OutboxItem> items) => _db.transaction((txn) async {
    for (final item in items) {
      await txn.insert('outbox', outboxRow(item));
    }
  });

  @override
  Future<List<OutboxItem>> list() async => [
    for (final row in await _db.query('outbox', orderBy: 'seq'))
      outboxItem(row),
  ];

  @override
  Future<void> remove(int seq) =>
      _db.delete('outbox', where: 'seq = ?', whereArgs: [seq]);

  @override
  Future<void> noteFailure(int seq, String error, {required bool stuck}) =>
      _db.rawUpdate(
        'UPDATE outbox SET attempts = attempts + 1, last_error = ?, stuck = ? WHERE seq = ?',
        [error, if (stuck) 1 else 0, seq],
      );

  @override
  Future<void> clear() => _db.delete('outbox');
}

/// Moves the logs still to send from each file set aside next to [where] into [db], then renames
/// the file `.recovered-<ms>` so it is done once (`.unreadable-<ms>` if it still won't open).
Future<void> _recoverSetAside(
  DatabaseFactory f,
  Database db,
  String where,
  Duration wait,
  void Function(String)? note,
) async {
  final dir = Directory(p.dirname(where));
  final prefix = '${p.basename(where)}.broken-';
  final List<File> aside;
  try {
    aside = [
      for (final e in dir.listSync())
        if (e is File &&
            p.basename(e.path).startsWith(prefix) &&
            !p.basename(e.path).contains(RegExp(r'-(wal|shm|journal)$')))
          e,
    ];
  } on Object {
    return;
  }
  for (final file in aside) {
    try {
      final old = await openAnkrDatabase(
        factory: f,
        path: file.path,
        singleInstance: false,
      ).timeout(wait);
      final List<Map<String, Object?>> rows;
      try {
        rows = await old.query('outbox', orderBy: 'seq');
      } finally {
        await old.close();
      }
      await db.transaction((txn) async {
        for (final row in rows) {
          await txn.insert('outbox', {...row}..remove('seq'));
        }
      });
      _rename(file.path, file.path.replaceFirst('.broken-', '.recovered-'));
      note?.call(
        'recovered ${rows.length} unsent from ${p.basename(file.path)}',
      );
    } on Object catch (error) {
      // Kept for a look later, but not tried again on every launch.
      note?.call('could not recover ${p.basename(file.path)}: $error');
      _rename(file.path, file.path.replaceFirst('.broken-', '.unreadable-'));
    }
  }
}

/// Renames a database file with its -wal, -shm and -journal companions.
void _rename(String from, String to) {
  for (final suffix in const ['', '-wal', '-shm', '-journal']) {
    try {
      final part = File('$from$suffix');
      if (part.existsSync()) part.renameSync('$to$suffix');
    } on Object {
      // Left where it is; nothing depends on it.
    }
  }
}
