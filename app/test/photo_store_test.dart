// Seam: PhotoStore (unit: a fake fetch and in-memory or temp-folder files). A photo is fetched
// once, kept on the phone and in memory, shared by everyone who asks at the same time, and
// forgotten on sign-out; a photo kept on the phone shows with no signal.

import 'dart:io';
import 'dart:typed_data';

import 'package:ankr/data/photo_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final jpeg = Uint8List.fromList([0xff, 0xd8, 1, 2, 3]);
  late List<String> asked;
  late MemoryPhotoFiles files;
  late PhotoStore store;

  setUp(() {
    asked = [];
    files = MemoryPhotoFiles();
    store = PhotoStore(
      fetch: (url) async {
        asked.add(url);
        return jpeg;
      },
      files: files,
      keep: 2,
    );
  });

  test(
    'fetches once, keeps it on the phone, then answers from memory',
    () async {
      expect(store.peek('p1'), isNull);
      final first = await Future.wait([
        store.bytes('p1', '/api/photos/p1'),
        store.bytes('p1', '/api/photos/p1'),
      ]);
      expect(asked, ['/api/photos/p1']);
      expect(identical(first[0], first[1]), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(files.files['p1'], jpeg);
      expect(store.peek('p1'), same(first[0]));
    },
  );

  test('a photo kept on the phone shows without the server', () async {
    files.files['p2'] = jpeg;
    expect(await store.bytes('p2', '/api/photos/p2'), jpeg);
    expect(asked, isEmpty);
  });

  test('keeps only the most recently used photos in memory', () async {
    for (final id in ['a', 'b', 'c']) {
      await store.bytes(id, '/api/photos/$id');
    }
    expect(store.peek('a'), isNull);
    expect(store.peek('b'), isNotNull);
    expect(store.peek('c'), isNotNull);
  });

  test('sign-out forgets every photo, on the phone too', () async {
    await store.bytes('p1', '/api/photos/p1');
    await Future<void>.delayed(Duration.zero);
    await store.clear();
    expect(store.peek('p1'), isNull);
    expect(files.files, isEmpty);
  });

  test('a folder keeps photos by id and never writes a strange name', () async {
    final dir = await Directory.systemTemp.createTemp('ankr-photos');
    addTearDown(() => dir.delete(recursive: true));
    final folder = DirPhotoFiles(Directory('${dir.path}/photos'));
    await folder.write('3f2a-11', jpeg);
    await folder.write('../escape', jpeg);
    expect(await folder.read('3f2a-11'), jpeg);
    expect(await folder.read('../escape'), isNull);
    expect(File('${dir.path}/escape.jpg').existsSync(), isFalse);
    await folder.clear();
    expect(await folder.read('3f2a-11'), isNull);
  });
}
