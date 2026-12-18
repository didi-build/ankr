// Integration seam: the real SQLite schema and SqliteAnswerStore, through sqflite's desktop FFI
// driver (the same SQL the phone runs), in memory.

import 'package:ankr/data/database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('answers are kept, replaced by key and cleared', () async {
    final db = await openAnkrDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final store = SqliteAnswerStore(db);

    await store.write('settings', (json: '{"a":1}', fetchedAt: 1));
    await store.write('settings', (json: '{"a":2}', fetchedAt: 2));
    await store.write('account', (json: '{}', fetchedAt: 3));
    expect(await store.readAll(), {
      'settings': (json: '{"a":2}', fetchedAt: 2),
      'account': (json: '{}', fetchedAt: 3),
    });

    await store.clear();
    expect(await store.readAll(), isEmpty);
  });
}
