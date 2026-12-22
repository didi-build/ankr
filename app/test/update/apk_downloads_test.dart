// Seam: a download to a real folder (integration with the file system, a fake network). Proves a
// whole APK lands under its final name, a broken one leaves nothing behind, a finished one isn't
// downloaded twice, and an older build's file goes away.

import 'dart:async';
import 'dart:io';

import 'package:ankr/update/apk_downloads.dart';
import 'package:ankr/update/release_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late Directory root;
  late Directory folder;
  var requests = 0;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ankr-updates');
    folder = Directory('${root.path}/updates');
    requests = 0;
  });
  tearDown(() => root.delete(recursive: true));

  ApkDownloads downloads(Stream<List<int>> body, {int status = 200}) =>
      ApkDownloads(
        folder: folder,
        stall: const Duration(milliseconds: 200),
        client: MockClient.streaming((_, _) async {
          requests++;
          return http.StreamedResponse(body, status);
        }),
      );

  AppRelease build(int n) => AppRelease(
    build: n,
    version: '0.30.$n',
    apk: Uri.parse('https://x.test/a'),
    bytes: 4,
  );

  List<String> files() => [
    if (folder.existsSync())
      for (final f in folder.listSync()) f.uri.pathSegments.last,
  ];

  test('saves the whole APK and reports how far it is', () async {
    final seen = <double>[];
    final path = await downloads(
      Stream.fromIterable([
        [1, 2],
        [3, 4],
      ]),
    ).fetch(build(140), seen.add);
    expect(File(path).readAsBytesSync(), [1, 2, 3, 4]);
    expect(seen, [0.5, 1.0]);
    expect(files(), ['ankr-140.apk']);
  });

  test('a finished APK is used again; a newer one replaces it', () async {
    await downloads(Stream.value([1, 2, 3, 4])).fetch(build(140), (_) {});
    await downloads(const Stream.empty()).fetch(build(140), (_) {});
    expect(requests, 1);
    await downloads(Stream.value([5, 6, 7, 8])).fetch(build(141), (_) {});
    expect(files(), ['ankr-141.apk']);
  });

  test('a cut-off, refused or stalled download leaves no file', () async {
    final stalled = StreamController<List<int>>()..add([1]);
    for (final broken in [
      downloads(Stream.value([1, 2])),
      downloads(Stream.value([1, 2, 3, 4]), status: 404),
      downloads(stalled.stream),
    ]) {
      await expectLater(broken.fetch(build(140), (_) {}), throwsException);
      expect(files(), isEmpty);
    }
  });
}
