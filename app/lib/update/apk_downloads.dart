// Ankr's downloaded updates, one APK file per build in a folder of the phone's cache. A download is
// written beside its final name and moved there only once every byte is in, so a file under its
// final name is always whole and can be installed again without a second download.

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'release_feed.dart';

/// Gets a build's APK onto the phone and answers its path; [onProgress] hears 0 to 1.
typedef FetchApk = Future<String> Function(
  AppRelease release,
  void Function(double done) onProgress,
);

class ApkDownloads {
  const ApkDownloads({
    required this.client,
    required this.folder,
    this.stall = const Duration(seconds: 30),
  });

  final http.Client client;
  final Directory folder;

  /// How long the download may go without a byte before it counts as failed.
  final Duration stall;

  File _file(int build) => File(p.join(folder.path, 'ankr-$build.apk'));

  Future<String> fetch(
    AppRelease release,
    void Function(double done) onProgress,
  ) async {
    final file = _file(release.build);
    if (await file.exists() && await file.length() == release.bytes) {
      return file.path;
    }
    // Only the newest build is worth keeping (60 MB each).
    await clear();
    await folder.create(recursive: true);
    final part = File('${file.path}.part');
    try {
      final response = await client
          .send(http.Request('GET', release.apk))
          .timeout(stall);
      if (response.statusCode != 200) {
        throw http.ClientException('The APK answered ${response.statusCode}');
      }
      var got = 0;
      final sink = part.openWrite();
      try {
        await sink.addStream(
          response.stream.timeout(stall).map((chunk) {
            got += chunk.length;
            onProgress((got / release.bytes).clamp(0, 1));
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      if (got != release.bytes) {
        throw http.ClientException('Got $got of ${release.bytes} bytes');
      }
      await part.rename(file.path);
      return file.path;
    } on Object {
      if (await part.exists()) await part.delete();
      rethrow;
    }
  }

  Future<void> clear() async {
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
