// Small things asked of the phone through DeviceChannel.kt. The phone's time zone: Today, Days and
// every new log read times in it (the web app does the same with the browser's zone); it is read
// again whenever the app comes back, so a trip across zones shows up without a restart. Saving a
// file to Downloads (Export my data) and opening a page in the browser (Privacy).

import 'package:flutter/services.dart';

import 'core/local_time.dart';

/// Where the phone's zone comes from (the method channel on the phone, a fixed zone in tests).
typedef ZoneSource = Future<String> Function();

const _channel = MethodChannel('build.didi.ankr/device');

/// The phone's IANA zone; UTC if the phone names one the time zone data doesn't know.
Future<String> phoneTimeZone() async {
  final zone = await _channel.invokeMethod<String>('timeZone');
  return zone != null && isValidTimeZone(zone) ? zone : 'UTC';
}

/// Where the app's database file lives on the phone.
Future<String?> phoneDatabasePath() =>
    _channel.invokeMethod<String>('databasePath');

/// Saves [bytes] as [name] in the phone's Downloads. Answers where it went ("Downloads").
typedef SaveDownload = Future<String> Function(
  String name,
  String mime,
  Uint8List bytes,
);

Future<String> phoneSaveDownload(
  String name,
  String mime,
  Uint8List bytes,
) async =>
    await _channel.invokeMethod<String>('saveDownload', {
      'name': name,
      'mime': mime,
      'bytes': bytes,
    }) ??
    'Downloads';

/// Opens [url] in the phone's browser; false if nothing could open it.
typedef OpenUrl = Future<bool> Function(Uri url);

Future<bool> phoneOpenUrl(Uri url) async =>
    await _channel.invokeMethod<bool>('openUrl', {'url': url.toString()}) ??
    false;
