// What an update asks of the phone (UpdatesChannel.kt): which build is installed, and Android's
// installer for a downloaded one. Only a build made to update itself (ANKR_SELF_UPDATE in
// app/android/app/build.gradle.kts) says what is installed; every other one (a store build, the
// test build, tests) answers null, and the app then never looks for updates.

import 'package:flutter/services.dart';

/// The Ankr on this phone: its build number, and the cache folder its updates download to.
typedef InstalledApp = ({int build, String folder});

abstract class PhoneUpdates {
  /// The installed build, or null when this build doesn't update itself.
  Future<InstalledApp?> installed();

  /// Opens Android's installer for the APK at [path]. Android asks the person to confirm (and, the
  /// first time, to allow installs from Ankr), and refuses an APK not signed with Ankr's key.
  Future<void> install(String path);
}

const _channel = MethodChannel('build.didi.ankr/updates');

class DevicePhoneUpdates implements PhoneUpdates {
  const DevicePhoneUpdates();

  @override
  Future<InstalledApp?> installed() async {
    try {
      final map = await _channel.invokeMethod<Map<Object?, Object?>>(
        'installed',
      );
      return switch (map) {
        {'build': final int build, 'folder': final String folder} => (
          build: build,
          folder: folder,
        ),
        _ => null,
      };
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> install(String path) =>
      _channel.invokeMethod<void>('install', {'path': path});
}

/// Off a phone: nothing updates itself.
class NoPhoneUpdates implements PhoneUpdates {
  const NoPhoneUpdates();

  @override
  Future<InstalledApp?> installed() async => null;

  @override
  Future<void> install(String path) async {}
}
