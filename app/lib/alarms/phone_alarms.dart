// What My rhythm and the Account sheet ask of the phone's alarms (AlarmsChannel.kt): what Android
// allows Ankr now, Android's page for one permission, a test nudge, the Developer log and
// the app's version. Off a phone (tests, desktop) there is nothing to ask: `perms` answers null,
// and the screens then show no permission step and no Developer section.

import 'dart:convert';

import 'package:flutter/services.dart';

import 'speed_meter.dart';

/// A channel My rhythm can turn on.
enum AlertChannel { notifications, alarms }

/// A permission Android gives Ankr, named as AppLinks.perms names it: notifications, overlay
/// (Display over other apps: the alarm's large banner), fullscreen (Full screen alerts: the anchor
/// screen on a locked phone).
enum PhonePermission { notifications, overlay, fullscreen }

/// What Android allows Ankr (AppLinks.perms): the [PhonePermission] names, plus exact (nudges on
/// time).
typedef PhonePerms = Set<String>;

/// What [channel] needs from Android, in the order My rhythm asks. Alarms need both the banner over
/// other apps and the full-screen anchor screen (the web's channelAllowed, src/app/android-app.ts).
List<PhonePermission> permissionsFor(AlertChannel channel) => switch (channel) {
  AlertChannel.notifications => const [PhonePermission.notifications],
  AlertChannel.alarms => const [
    PhonePermission.overlay,
    PhonePermission.fullscreen,
  ],
};

/// What [channel] needs that Android doesn't allow now.
List<PhonePermission> missingFor(PhonePerms perms, AlertChannel channel) => [
  for (final p in permissionsFor(channel))
    if (!perms.contains(p.name)) p,
];

/// True when Android allows everything [channel] needs.
bool channelAllowed(PhonePerms perms, AlertChannel channel) =>
    missingFor(perms, channel).isEmpty;

/// The phone's side of nudges, as screens use it (a fake in tests).
abstract class PhoneAlarms {
  /// What Android allows now, or null off a phone.
  Future<PhonePerms?> perms();

  /// Opens Android's page (or pop-up) for [permission] alone; the app comes back when it ends.
  Future<void> ask(PhonePermission permission);

  /// Rings a sample nudge in 10 seconds, with the person's alarm settings.
  Future<void> testNudge();

  /// Rings a commitment alarm in a few seconds ([testAlarmFor]), kept out of history.
  Future<void> testCommitment(Map<String, Object?> alarm);

  /// Opens the Developer log.
  Future<void> openDevLog();

  /// "v1.0.0 (24)", or null off a phone.
  Future<String?> version();

  /// The first screen is in view: the phone notes how long the app took to open.
  Future<void> opened();

  /// Frames drawn since the app opened, for the Developer log's speed readout.
  Future<void> frames(FrameStats stats);

  /// Each alarm kind's sound name ([AlarmSoundKind]), or null off a phone.
  Future<Map<AlarmSoundKind, String>?> sounds();

  /// Opens Android's sound list for [kind]; the app comes back when it ends.
  Future<void> pickSound(AlarmSoundKind kind);
}

/// The alarms that each have a sound of their own (AlarmSounds.java; Didi, 2026-12-21).
enum AlarmSoundKind { wake, commitment, food }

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
  Future<void> ask(PhonePermission permission) =>
      _call<void>('ask', {'permission': permission.name});

  @override
  Future<void> testNudge() => _call<void>('testNudge');

  @override
  Future<void> testCommitment(Map<String, Object?> alarm) =>
      _call<void>('testCommitment', {'alarm': jsonEncode(alarm)});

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

  @override
  Future<Map<AlarmSoundKind, String>?> sounds() async {
    final map = await _call<Map<Object?, Object?>>('sounds');
    if (map == null) return null;
    return {
      for (final kind in AlarmSoundKind.values)
        if (map[kind.name] case final String title) kind: title,
    };
  }

  @override
  Future<void> pickSound(AlarmSoundKind kind) =>
      _call<void>('pickSound', {'kind': kind.name});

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
  Future<void> ask(PhonePermission permission) async {}

  @override
  Future<void> testNudge() async {}

  @override
  Future<void> testCommitment(Map<String, Object?> alarm) async {}

  @override
  Future<void> openDevLog() async {}

  @override
  Future<String?> version() async => null;

  @override
  Future<void> opened() async {}

  @override
  Future<void> frames(FrameStats stats) async {}

  @override
  Future<Map<AlarmSoundKind, String>?> sounds() async => null;

  @override
  Future<void> pickSound(AlarmSoundKind kind) async {}
}
