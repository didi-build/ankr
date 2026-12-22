// Keeps Ankr itself up to date (ADR 0034): looks for a newer build when the app opens or comes back
// (at most every 10 minutes) and when asked, then downloads it and opens Android's installer on one
// tap. Nothing downloads without that tap. A build that doesn't update itself stays [UpdateStep.off].

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/local_time.dart';
import '../core/types.dart';
import 'apk_downloads.dart';
import 'phone_updates.dart';
import 'release_feed.dart';

enum UpdateStep {
  /// This build doesn't update itself.
  off,

  /// Nothing newer is known.
  none,

  /// A newer build is out.
  available,
  downloading,

  /// Downloaded: Android's installer was opened, and can be opened again.
  ready,

  /// The download or the installer didn't work; a tap tries again.
  failed,
}

/// How the last look for a newer build went.
enum UpdateCheck { idle, checking, done, failed }

class AppUpdater extends ChangeNotifier {
  AppUpdater({
    required this._client,
    required this._phone,
    required this._clock,
    this._fetchApk,
  });

  final http.Client _client;
  final PhoneUpdates _phone;
  final Clock _clock;

  /// Replaces the real download in widget tests, where file work never finishes.
  final FetchApk? _fetchApk;

  /// GitHub answers 60 reads an hour per address without a token.
  static const checkEveryMs = 10 * minuteMs;

  InstalledApp? _installed;
  AppRelease? _release;
  int? _checkedAt;
  int? _hidden;
  UpdateStep _step = UpdateStep.off;
  UpdateCheck _check = UpdateCheck.idle;
  double _progress = 0;

  UpdateStep get step => _step;
  UpdateCheck get lastCheck => _check;

  /// The newer build, once one is known.
  AppRelease? get release => _release;

  /// How much of the download is in, 0 to 1.
  double get progress => _progress;

  /// Whether Today shows the update: one is known and it wasn't closed for that build.
  bool get showOnToday => switch (_step) {
    UpdateStep.off || UpdateStep.none => false,
    _ => _release?.build != _hidden,
  };

  /// Asks the phone what is installed, then looks for a newer build. Call once at open.
  Future<void> start() async {
    _installed = await _phone.installed();
    if (_installed == null) return;
    _step = UpdateStep.none;
    notifyListeners();
    await check();
  }

  /// The app came back to the screen: look again if the last answer is old.
  void resumed() {
    final at = _checkedAt;
    if (at == null || _clock.now() - at >= checkEveryMs) check().ignore();
  }

  /// Looks for a newer build now. Without an answer, what was known stays.
  Future<void> check() async {
    final installed = _installed;
    if (installed == null ||
        _check == UpdateCheck.checking ||
        _step == UpdateStep.downloading) {
      return;
    }
    _check = UpdateCheck.checking;
    notifyListeners();
    try {
      final newest = await newestRelease(_client);
      _checkedAt = _clock.now();
      _check = UpdateCheck.done;
      // A tap may have started the download meanwhile: leave that one alone.
      if (_step != UpdateStep.downloading &&
          newest != null &&
          newest.build > installed.build &&
          newest.build != _release?.build) {
        _release = newest;
        _step = UpdateStep.available;
      }
    } on Object {
      _check = UpdateCheck.failed;
    }
    notifyListeners();
  }

  /// Download, Install and Try again: gets the APK (at once if it is already here) and opens
  /// Android's installer.
  Future<void> update() async {
    final release = _release;
    final installed = _installed;
    if (release == null ||
        installed == null ||
        _step == UpdateStep.downloading) {
      return;
    }
    _step = UpdateStep.downloading;
    _progress = 0;
    notifyListeners();
    try {
      final fetch =
          _fetchApk ??
          ApkDownloads(
            client: _client,
            folder: Directory(installed.folder),
          ).fetch;
      final path = await fetch(release, _downloaded);
      await _phone.install(path);
      _step = UpdateStep.ready;
    } on Object {
      _step = UpdateStep.failed;
    }
    notifyListeners();
  }

  /// Redraws once per whole percent, not once per chunk.
  void _downloaded(double done) {
    final before = (_progress * 100).floor();
    _progress = done;
    if ((done * 100).floor() != before) notifyListeners();
  }

  /// Closed on Today: it stops showing this build until the app is opened fresh. Account still does.
  void hide() {
    _hidden = _release?.build;
    notifyListeners();
  }
}
