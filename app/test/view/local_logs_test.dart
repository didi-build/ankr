// Seam: merging the phone's own logs into the server's day (pure). Proves a log waiting in the
// outbox shows in its day with its photo bytes and its name, that the server's copy wins once it
// has the log, that a photo added to a stored entry shows from the phone until uploaded, and that
// logs of other days stay out.

import 'dart:typed_data';

import 'package:ankr/core/local_time.dart';
import 'package:ankr/data/models.dart';
import 'package:ankr/data/outbox.dart';
import 'package:ankr/view/local_logs.dart';
import 'package:flutter_test/flutter_test.dart';

const zone = 'America/Toronto';
const monday = '2026-12-14';

int at(String local) =>
    DateTime.parse('${local}Z').millisecondsSinceEpoch + 5 * hourMs;

DayView serverDay(List<Map<String, Object?>> entries) =>
    DayView.fromJson({'day': monday, 'closed': null, 'entries': entries});

Map<String, Object?> stored(String id, String time, String name) => {
  'id': id,
  'startedAt': at(time),
  'tz': zone,
  'day': monday,
  'note': null,
  'createdAt': at(time),
  'name': name,
  'gapMs': null,
  'duringTheNight': false,
  'photos': <Map<String, Object?>>[
    {
      'id': '$id-p0',
      'entryId': id,
      'takenAt': at(time),
      'position': 0,
      'width': 1600,
      'height': 1200,
      'uploadedAt': at(time),
      'url': '/api/photos/$id-p0',
    },
  ],
};

void main() {
  initTimeZones();
  final jpeg = Uint8List.fromList([1, 2, 3]);

  DayView merge(DayView server, List<OutboxItem> local) =>
      withLocalLogs(server, local: local, zone: zone, cutoffMinutes: 300);

  test('the server’s day comes back as it is when nothing is on the phone', () {
    final server = serverDay([stored('e0', '2026-12-14T09:40', 'Breakfast')]);
    expect(identical(merge(server, const []), server), isTrue);
  });

  test(
    'a waiting log shows in its day, named, with its photo from the phone',
    () {
      final server = serverDay([stored('e0', '2026-12-14T09:40', 'Breakfast')]);
      final day = merge(server, [
        EntryItem(
          entryId: 'n1',
          startedAt: at('2026-12-14T12:20'),
          tz: zone,
          note: 'Soup',
        ),
        PhotoItem(
          entryId: 'n1',
          photoId: 'n1-p0',
          takenAt: at('2026-12-14T12:20'),
          jpeg: jpeg,
        ),
      ]);
      expect(day.entries.map((e) => (e.id, e.name.label)), [
        ('e0', 'Breakfast'),
        ('n1', 'Lunch'),
      ]);
      final fresh = day.entries.last;
      expect(fresh.note, 'Soup');
      expect(fresh.gapMs, at('2026-12-14T12:20') - at('2026-12-14T09:40'));
      expect(fresh.photos.single.bytes, jpeg);
      expect(day.entries.first.photos.single.url, '/api/photos/e0-p0');
    },
  );

  test('once the server has the log, its copy is used', () {
    final server = serverDay([stored('n1', '2026-12-14T12:20', 'Lunch')]);
    final day = merge(server, [
      EntryItem(entryId: 'n1', startedAt: at('2026-12-14T12:20'), tz: zone),
    ]);
    expect(day.entries.single.photos.single.url, '/api/photos/n1-p0');
  });

  test('a photo not yet uploaded to a stored entry shows from the phone', () {
    final entry = stored('e0', '2026-12-14T09:40', 'Breakfast');
    (entry['photos']! as List).add(<String, Object?>{
      'id': 'e0-p1',
      'entryId': 'e0',
      'takenAt': at('2026-12-14T09:42'),
      'position': 1,
      'width': 1600,
      'height': 1200,
      'uploadedAt': null,
      'url': null,
    });
    final day = merge(serverDay([entry]), [
      PhotoItem(
        entryId: 'e0',
        photoId: 'e0-p1',
        takenAt: at('2026-12-14T09:42'),
        jpeg: jpeg,
      ),
      PhotoItem(
        entryId: 'e0',
        photoId: 'e0-p2',
        takenAt: at('2026-12-14T09:43'),
        jpeg: jpeg,
      ),
    ]);
    final photos = day.entries.single.photos;
    expect(photos.map((p) => p.id), ['e0-p0', 'e0-p1', 'e0-p2']);
    expect(photos[1].bytes, jpeg);
    expect(photos[2].bytes, jpeg);
  });

  test('a log of another day stays out', () {
    final server = serverDay([stored('e0', '2026-12-14T09:40', 'Breakfast')]);
    final day = merge(server, [
      // 6 am Tuesday is past Monday's 5 am cutoff.
      EntryItem(entryId: 'n1', startedAt: at('2026-12-15T06:00'), tz: zone),
    ]);
    expect(identical(day, server), isTrue);
  });

  test(
    'the entries waiting to send: their own request or a photo of theirs',
    () {
      expect(
        waitingEntryIds([
          EntryItem(entryId: 'n1', startedAt: at('2026-12-14T12:20'), tz: zone),
          PhotoItem(
            entryId: 'e0',
            photoId: 'e0-p1',
            takenAt: at('2026-12-14T09:42'),
            jpeg: jpeg,
          ),
          CloseDayItem(day: '2026-12-14'),
        ]),
        {'n1', 'e0'},
      );
    },
  );

  test('a changed note shows at once, the last change winning', () {
    final server = serverDay([stored('e0', '2026-12-14T09:40', 'Breakfast')]);
    final day = merge(server, const [
      NoteItem(entryId: 'e0', note: 'Oats'),
      NoteItem(entryId: 'e0', note: 'Oats and berries'),
    ]);
    expect(day.entries.single.note, 'Oats and berries');
    expect(day.entries.single.photos.single.url, '/api/photos/e0-p0');
    final cleared = merge(day, const [NoteItem(entryId: 'e0', note: null)]);
    expect(cleared.entries.single.note, isNull);
    expect(waitingEntryIds(const [NoteItem(entryId: 'e0', note: '')]), {'e0'});
  });

  test('a deleted log leaves, and the day is named and spaced without it', () {
    final server = serverDay([
      stored('e0', '2026-12-14T09:40', 'Breakfast'),
      stored('e1', '2026-12-14T12:10', 'Lunch'),
      stored('e2', '2026-12-14T13:10', 'Afternoon snack'),
    ]);
    final day = merge(server, const [DeleteEntryItem(entryId: 'e1')]);
    expect(day.entries.map((e) => (e.id, e.name.label)), [
      ('e0', 'Breakfast'),
      ('e2', 'Lunch'),
    ]);
    expect(day.entries.last.gapMs, 210 * minuteMs);
  });

  test('a log sent and then deleted does not come back from the phone', () {
    final day = merge(serverDay([]), [
      EntryItem(entryId: 'n1', startedAt: at('2026-12-14T12:20'), tz: zone),
      const DeleteEntryItem(entryId: 'n1'),
    ]);
    expect(day.entries, isEmpty);
  });
}
