// Seam: GitHub's release list (unit: JSON in, the newest Ankr build out). Proves the updater picks
// the highest build, only ever the real app's APK, and nothing it doesn't recognise.

import 'package:ankr/update/release_feed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

void main() {
  test('picks the highest build, whatever the order', () {
    final newest = newestOf([release(134), release(139), release(99)]);
    expect(newest?.build, 139);
    expect(newest?.version, '0.30.139');
    expect(newest?.bytes, 1000);
    expect(newest?.apk.path, endsWith('/flutter-next-139/ankr.apk'));
  });

  test('passes over the test app, other releases and odd shapes', () {
    final onlyNext = release(150)
      ..['assets'] = [
        {
          'name': 'ankr-next.apk',
          'size': 5,
          'browser_download_url': 'https://x',
        },
      ];
    final newest = newestOf([
      onlyNext,
      release(160)..['tag_name'] = 'android-build-160',
      {'tag_name': 'flutter-next-170'},
      release(180)..['name'] = 'Ankr, Flutter build 180',
      'nonsense',
      release(139),
    ]);
    expect(newest?.build, 139);
    expect(newestOf([onlyNext]), isNull);
    expect(newestOf({'message': 'Not Found'}), isNull);
  });

  test('throws when GitHub refuses (its hourly limit)', () {
    final client = MockClient((_) async => http.Response('{}', 403));
    expect(newestRelease(client), throwsA(isA<http.ClientException>()));
  });
}
