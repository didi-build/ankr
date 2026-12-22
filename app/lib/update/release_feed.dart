// Where a newer Ankr is found (ADR 0034): the repo's public GitHub releases, read without a token.
// CI publishes each main build as "flutter-next-<build>", and <build> is also the APK's versionCode,
// so the tag alone says whether a release is newer; the release's name
// ("Ankr 0.30.145") carries the version people read. Only the asset named exactly "ankr.apk" counts:
// the same releases carry ankr-next.apk, a different app.

import 'dart:convert';

import 'package:http/http.dart' as http;

/// A published Ankr build.
class AppRelease {
  const AppRelease({
    required this.build,
    required this.version,
    required this.apk,
    required this.bytes,
  });

  /// The build number: the tag's number and the APK's versionCode.
  final int build;

  /// The version people read, "0.30.145", from the release's name.
  final String version;

  /// Where ankr.apk downloads from.
  final Uri apk;

  /// The APK's size, to show it and to tell a whole download from a broken one.
  final int bytes;
}

final releasesUrl = Uri.parse(
  'https://api.github.com/repos/didi-build/ankr/releases?per_page=10',
);

final _tag = RegExp(r'^flutter-next-(\d+)$');
final _name = RegExp(r'^Ankr (\d+\.\d+\.\d+)$');

/// The newest build published, or null when none is listed. Throws when GitHub can't be read.
Future<AppRelease?> newestRelease(http.Client client) async {
  final response = await client
      .get(releasesUrl, headers: {'accept': 'application/vnd.github+json'})
      .timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) {
    throw http.ClientException('GitHub said ${response.statusCode}');
  }
  return newestOf(jsonDecode(utf8.decode(response.bodyBytes)));
}

/// The newest build in GitHub's release list; anything that isn't an Ankr build is passed over.
AppRelease? newestOf(Object? releases) {
  AppRelease? newest;
  if (releases is! List<Object?>) return null;
  for (final json in releases) {
    final release = _releaseOf(json);
    if (release != null && release.build > (newest?.build ?? 0)) {
      newest = release;
    }
  }
  return newest;
}

AppRelease? _releaseOf(Object? json) {
  if (json case {
    'tag_name': final String tag,
    'name': final String name,
    'assets': final List<Object?> assets,
  }) {
    final build = int.tryParse(_tag.firstMatch(tag)?.group(1) ?? '');
    final version = _name.firstMatch(name)?.group(1);
    if (build == null || version == null) return null;
    for (final asset in assets) {
      if (asset case {
        'name': 'ankr.apk',
        'size': final int bytes,
        'browser_download_url': final String url,
      }) {
        return AppRelease(
          build: build,
          version: version,
          apk: Uri.parse(url),
          bytes: bytes,
        );
      }
    }
  }
  return null;
}
