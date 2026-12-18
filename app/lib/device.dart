// The phone's time zone, from DeviceChannel.kt. Today, Days and every new log read times in it
// (the web app does the same with the browser's zone). It is read again whenever the app comes
// back, so a trip across zones shows up without a restart.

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
