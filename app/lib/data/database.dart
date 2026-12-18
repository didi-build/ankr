// The app's SQLite database on the phone (ADR 0029, decision 5). Version 1 keeps the server's last
// answers (the data cache); the outbox of unsent logs joins it in version 2.

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'data_cache.dart';

const _version = 1;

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
