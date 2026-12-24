// Unit seam: LogEdits over a real Outbox (memory store, a server that answers 200) and PhotoStore,
// in fake time. Proves Undo keeps the delete on the phone, that it goes after 7 s or when the app
// is left, and that the phone's copies of the photos go with it.

import 'dart:convert';
import 'dart:typed_data';

import 'package:ankr/core/types.dart';
import 'package:ankr/data/api.dart';
import 'package:ankr/data/log_edits.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/data/photo_store.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late List<String> sent;
  late MemoryPhotoFiles files;
  late Outbox outbox;
  late LogEdits edits;

  setUp(() {
    sent = [];
    files = MemoryPhotoFiles()..files['p1'] = Uint8List(1);
    outbox = Outbox(
      store: MemoryOutboxStore(),
      transport: AnkrApi(
        client: MockClient((r) async {
          sent.add('${r.method} ${r.url.path} ${r.body}'.trim());
          return http.Response(jsonEncode({}), 200);
        }),
        baseUrl: Uri.parse('https://ankr.test'),
        token: () async => 'tok',
      ),
      clock: const FixedClock(1000),
    );
    edits = LogEdits(
      outbox: outbox,
      photos: PhotoStore(fetch: (_) async => Uint8List(0), files: files),
    );
  });

  void deleteLunch(FakeAsync time) {
    edits.deleteEntry('e1', name: 'Lunch', photoIds: ['p1']).ignore();
    time.flushMicrotasks();
    expect(edits.value, (text: 'Lunch deleted', canUndo: true));
  }

  test('Undo within 7 s: nothing is sent and the photo stays', () {
    fakeAsync((time) {
      deleteLunch(time);
      time.elapse(const Duration(seconds: 6));
      edits.undo();
      time.elapse(const Duration(minutes: 1));
      expect(edits.value, isNull);
      expect(outbox.local, isEmpty);
      expect(sent, isEmpty);
      expect(files.files, contains('p1'));
    });
  });

  test('after 7 s the delete goes, and the photo leaves the phone', () {
    fakeAsync((time) {
      deleteLunch(time);
      time.elapse(LogEdits.undoFor);
      expect(edits.value, isNull);
      expect(sent, ['DELETE /api/entries/e1']);
      expect(files.files, isEmpty);
    });
  });

  test('leaving the app sends it at once', () {
    fakeAsync((time) {
      deleteLunch(time);
      edits.settle().ignore();
      time.flushMicrotasks();
      expect(sent, ['DELETE /api/entries/e1']);
      edits.undo();
      time.elapse(const Duration(minutes: 1));
      expect(sent, hasLength(1));
    });
  });

  test('an offered Undo puts the change back once, and ends after 7 s', () {
    fakeAsync((time) {
      var back = 0;
      void offer() {
        edits.offerUndo('Gym deleted', () => back++).ignore();
        time.flushMicrotasks();
        expect(edits.value, (text: 'Gym deleted', canUndo: true));
      }

      offer();
      edits
        ..undo()
        ..undo();
      expect(back, 1);
      expect(edits.value, isNull);
      offer();
      time.elapse(LogEdits.undoFor);
      edits.undo();
      expect(back, 1);
      expect(sent, isEmpty);
    });
  });

  test('a note is trimmed, a blank one taken away, and says so for 3 s', () {
    fakeAsync((time) {
      edits.saveNote('e1', ' Soup ').ignore();
      time.flushMicrotasks();
      expect(edits.value, (text: 'Note saved', canUndo: false));
      time.elapse(LogEdits.noticeFor);
      expect(edits.value, isNull);
      edits.saveNote('e1', '  ').ignore();
      time.elapse(LogEdits.noticeFor);
      expect(sent, [
        'PUT /api/entries/e1/note {"note":"Soup"}',
        'PUT /api/entries/e1/note {"note":null}',
      ]);
    });
  });

  test('a run set by hand: Undo takes it away, or puts the last one back', () {
    fakeAsync((time) {
      void put(int startAt, [DayRun? before]) {
        edits
            .putRun(
              runId: 'r1',
              day: '2026-12-14',
              body: {'kind': 'commitment', 'startAt': startAt},
              text: 'Gym set',
              before: before,
            )
            .ignore();
        time.flushMicrotasks();
        expect(edits.value, (text: 'Gym set', canUndo: true));
      }

      Object? startAt() {
        final run = outbox.local.whereType<RunItem>().last.run;
        return run.deleted ? 'deleted' : run.body['startAt'];
      }

      put(1);
      final first = outbox.local.whereType<RunItem>().last.run;
      put(2, first);
      expect(startAt(), 2);
      edits.undo();
      time.flushMicrotasks();
      expect(startAt(), 1);
      put(3);
      edits.undo();
      time.flushMicrotasks();
      expect(startAt(), 'deleted');
    });
  });
}
