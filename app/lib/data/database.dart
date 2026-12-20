// The app's SQLite database on the phone (ADR 0029, decision 5). Version 1 keeps the server's last
// answers (the data cache); version 2 adds the outbox of logs not yet on the server (ADR 0010);
// version 3 lets the outbox carry JSON (routines and alarm runs, ADR 0031).

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'data_cache.dart';
import 'outbox.dart';

const _version = 3;

/// Opens (and creates or upgrades) the database. [factory] and [path] are for tests.
Future<Database> openAnkrDatabase({
  DatabaseFactory? factory,
  String? path,
}) async {
  final f = factory ?? databaseFactory;
  final where = path ?? p.join(await f.getDatabasesPath(), 'ankr.db');
  return f.openDatabase(
    where,
    options: OpenDatabaseOptions(
      version: _version,
      onCreate: (db, version) => _upgrade(db, 0, version),
      onUpgrade: _upgrade,
    ),
  );
}

/// Each step brings the database from one version to the next, so any old copy can catch up.
Future<void> _upgrade(Database db, int from, int to) async {
  if (from < 1) {
    await db.execute('''
      CREATE TABLE answers (
        key TEXT PRIMARY KEY,
        json TEXT NOT NULL,
        fetched_at INTEGER NOT NULL
      )''');
  }
  if (from < 2) {
    // One row per request still to send, in the order they must go (`seq`). `stuck` marks a
    // request the server refused for good; it stays, so nothing is lost, but no longer blocks.
    await db.execute('''
      CREATE TABLE outbox (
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
    await db.execute('ALTER TABLE outbox ADD COLUMN json TEXT');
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
