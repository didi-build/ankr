// What My rhythm and the Account sheet ask of the phone's alarms (AlarmsChannel.kt): what Android
// allows Ankr now, Android's permission step for a channel, a test nudge, the Developer log and
// the app's version. Off a phone (tests, desktop) there is nothing to ask: `perms` answers null,
// and the screens then show no permission step and no Developer section.

import 'package:flutter/services.dart';

import 'speed_meter.dart';

/// A channel My rhythm can turn on, and the permission it needs from Android.
enum AlertChannel { notifications, alarms }

/// What Android allows Ankr (AppLinks.perms): notifications, overlay (the large banner),
/// fullscreen (the anchor screen), exact (nudges on time).
typedef PhonePerms = Set<String>;

/// True when Android allows what [channel] needs. Alarms need both the banner over other apps and
/// the full-screen anchor screen (the web's channelAllowed, src/app/android-app.ts).
bool channelAllowed(PhonePerms perms, AlertChannel channel) =>
    switch (channel) {
      AlertChannel.notifications => perms.contains('notifications'),
      AlertChannel.alarms =>
        perms.contains('overlay') && perms.contains('fullscreen'),
    };

/// The phone's side of nudges, as screens use it (a fake in tests).
abstract class PhoneAlarms {
  /// What Android allows now, or null off a phone.
  Future<PhonePerms?> perms();

  /// Starts Android's permission step for [channel]; the app comes back when it ends.
  Future<void> ask(AlertChannel channel);

  /// Rings a sample nudge in 10 seconds, with the person's alarm settings.
  Future<void> testNudge();

  /// Opens the Developer log.
  Future<void> openDevLog();

  /// "v1.0.0 (24)", or null off a phone.
  Future<String?> version();

  /// The first screen is in view: the phone notes how long the app took to open.
  Future<void> opened();

  /// Frames drawn since the app opened, for the Developer log's speed readout.
  Future<void> frames(FrameStats stats);
}

const _channel = MethodChannel('build.didi.ankr/alarms');

class DevicePhoneAlarms implements PhoneAlarms {
  const DevicePhoneAlarms();

  @override
  Future<PhonePerms?> perms() async {
    final text = await _call<String>('perms');
    if (text == null) return null;
    return text.split(',').where((p) => p.isNotEmpty).toSet();
  }

  @override
  Future<void> ask(AlertChannel channel) =>
      _call<void>('ask', {'channel': channel.name});

  @override
  Future<void> testNudge() => _call<void>('testNudge');

  @override
  Future<void> openDevLog() => _call<void>('openDevLog');

  @override
  Future<String?> version() => _call<String>('version');

  @override
  Future<void> opened() => _call<void>('opened');

  @override
  Future<void> frames(FrameStats stats) => _call<void>('frames', {
    'frames': stats.frames,
    'slow': stats.slow,
    'worstMs': stats.worstMs,
  });

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// Off a phone: nothing to ask.
class NoPhoneAlarms implements PhoneAlarms {
  const NoPhoneAlarms();

  @override
  Future<PhonePerms?> perms() async => null;

  @override
  Future<void> ask(AlertChannel channel) async {}

  @override
  Future<void> testNudge() async {}

  @override
  Future<void> openDevLog() async {}

  @override
  Future<String?> version() async => null;

  @override
  Future<void> opened() async {}

  @override
  Future<void> frames(FrameStats stats) async {}
}
