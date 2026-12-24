// Integration seam: the real SQLite schema and SqliteAnswerStore, through sqflite's desktop FFI
// driver (the same SQL the phone runs), in memory.

import 'dart:io';
import 'dart:typed_data';

import 'package:ankr/core/routines.dart';
import 'package:ankr/data/database.dart';
import 'package:ankr/data/outbox.dart';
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

  test(
    'the outbox keeps items in order, with failures and stuck marks',
    () async {
      final db = await openAnkrDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      );
      addTearDown(db.close);
      final store = SqliteOutboxStore(db);
      final jpeg = Uint8List.fromList([1, 2, 3]);

      await store.addAll([
        const EntryItem(
          entryId: 'e',
          startedAt: 5,
          tz: 'UTC',
          note: 'n',
          createdAt: 9,
        ),
        PhotoItem(
          entryId: 'e',
          photoId: 'p',
          takenAt: 6,
          jpeg: jpeg,
          createdAt: 9,
        ),
        const CloseDayItem(day: '2026-12-18', createdAt: 9),
        const NoteItem(entryId: 'e', note: 'm', createdAt: 9),
        const DeleteEntryItem(entryId: 'e', createdAt: 9),
      ]);
      var items = await store.list();
      expect(items.map((i) => i.runtimeType), [
        EntryItem,
        PhotoItem,
        CloseDayItem,
        NoteItem,
        DeleteEntryItem,
      ]);
      final note = items[3] as NoteItem;
      expect((note.entryId, note.note), ('e', 'm'));
      expect((items[4] as DeleteEntryItem).entryId, 'e');
      expect((items[1] as PhotoItem).jpeg, jpeg);
      expect((items[0] as EntryItem).note, 'n');

      await store.noteFailure(items[0].seq, 'offline', stuck: false);
      await store.noteFailure(items[0].seq, 'refused', stuck: true);
      await store.remove(items[2].seq);
      items = await store.list();
      expect(items.length, 4);
      expect(items[0].attempts, 2);
      expect(items[0].lastError, 'refused');
      expect(items[0].stuck, isTrue);
    },
  );

  test('a version 1 database upgrades and keeps its answers', () async {
    final dir = await Directory.systemTemp.createTemp('ankr-db');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/ankr.db';
    final v1 = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE answers (key TEXT PRIMARY KEY, json TEXT NOT NULL, '
            'fetched_at INTEGER NOT NULL)',
          );
          await db.insert('answers', {
            'key': 'settings',
            'json': '{}',
            'fetched_at': 1,
          });
        },
      ),
    );
    await v1.close();

    final db = await openAnkrDatabase(factory: databaseFactoryFfi, path: path);
    addTearDown(db.close);
    expect(await db.getVersion(), 3);
    expect((await SqliteAnswerStore(db).readAll()).keys, ['settings']);
    expect(await SqliteOutboxStore(db).list(), isEmpty);
  });

  test('the outbox keeps routines and alarm runs as JSON', () async {
    final db = await openAnkrDatabase(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final store = SqliteOutboxStore(db);
    final routines = defaultRoutines.copyWith(
      wake: defaultRoutines.wake.copyWith(on: true, minutes: 420),
    );
    await store.addAll([
      RoutinesItem(routines: routines, createdAt: 1),
      const RunItem(
        runId: 'r1',
        day: '2026-12-21',
        updatedAt: 7,
        body: {'kind': 'wake', 'snoozes': 2},
        createdAt: 7,
      ),
    ]);
    final items = await store.list();
    expect((items[0] as RoutinesItem).routines.toJson(), routines.toJson());
    final run = items[1] as RunItem;
    expect((run.runId, run.day, run.updatedAt), ('r1', '2026-12-21', 7));
    expect(run.body, {'kind': 'wake', 'snoozes': 2});
  });

  test(
    'a database file that will not open is moved aside and a fresh one made',
    () async {
      final dir = await Directory.systemTemp.createTemp('ankr-db');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/ankr.db';
      File(path).writeAsStringSync('this is not a database, ' * 200);
      final steps = <String>[];

      final db = await openAnkrDatabaseOrFresh(
        factory: databaseFactoryFfi,
        path: path,
        note: steps.add,
      );
      addTearDown(db.close);

      expect(await db.getVersion(), 3);
      expect(await SqliteOutboxStore(db).list(), isEmpty);
      expect(steps.first, startsWith('database did not open'));
      expect(steps, contains('fresh database open'));
      final kept = dir
          .listSync()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => n.startsWith('ankr.db.unreadable-'));
      expect(kept, hasLength(1));
    },
  );

  test('a database that opens is used as it is', () async {
    final dir = await Directory.systemTemp.createTemp('ankr-db');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/ankr.db';
    final first = await openAnkrDatabase(
      factory: databaseFactoryFfi,
      path: path,
    );
    await SqliteAnswerStore(first)
        .write('settings', (json: '{}', fetchedAt: 1));
    await first.close();
    final steps = <String>[];

    final db = await openAnkrDatabaseOrFresh(
      factory: databaseFactoryFfi,
      path: path,
      note: steps.add,
    );
    addTearDown(db.close);

    expect((await SqliteAnswerStore(db).readAll()).keys, ['settings']);
    expect(steps, isEmpty);
  });

  test('a database an older build lowered to version 2 opens again (json column already there)', () async {
    final dir = await Directory.systemTemp.createTemp('ankr-db');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/ankr.db';
    final v3 = await openAnkrDatabase(factory: databaseFactoryFfi, path: path);
    await v3.setVersion(2);
    await v3.close();

    final db = await openAnkrDatabase(factory: databaseFactoryFfi, path: path);
    addTearDown(db.close);
    expect(await db.getVersion(), 3);
  });

  test(
    'unsent items in a set-aside file are moved into the new one, once',
    () async {
      final dir = await Directory.systemTemp.createTemp('ankr-db');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/ankr.db';
      final old = await openAnkrDatabase(
        factory: databaseFactoryFfi,
        path: '$path.broken-1',
      );
      await SqliteOutboxStore(old).addAll([
        const RunItem(runId: 'r1', day: '2026-12-21', updatedAt: 7, body: {}),
      ]);
      await old.close();
      final steps = <String>[];

      final db = await openAnkrDatabaseOrFresh(
        factory: databaseFactoryFfi,
        path: path,
        note: steps.add,
      );

      final items = await SqliteOutboxStore(db).list();
      expect((items.single as RunItem).runId, 'r1');
      expect(steps, ['recovered 1 unsent from ankr.db.broken-1']);
      expect(File('$path.broken-1').existsSync(), isFalse);
      expect(File('$path.recovered-1').existsSync(), isTrue);
      await db.close();

      final again = await openAnkrDatabaseOrFresh(
        factory: databaseFactoryFfi,
        path: path,
        note: steps.add,
      );
      addTearDown(again.close);
      expect(await SqliteOutboxStore(again).list(), hasLength(1));
    },
  );
}
