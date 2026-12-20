// Mornings the phone's alarm code kept (WakeAlarms.java, ADR 0031): each change to a wake alarm's
// run (rang, snoozed, up, still up) is written on the phone, even with the app closed. The app
// takes them into the outbox when it opens or comes back, so they reach the server through the
// same idempotent PUTs as logs, and then tells the phone which ones it has. A run that changed
// again in between stays on the phone and comes over next time.

import 'dart:convert';

import 'package:flutter/services.dart';

import '../data/outbox.dart';

/// The phone's kept runs (a fake in tests).
abstract interface class PhoneRuns {
  /// The kept runs as a JSON array of {id, day, updatedAt, body}, or null off a phone.
  Future<String?> take();

  /// The runs the app has taken, as a JSON array of {id, updatedAt}.
  Future<void> done(String taken);
}

/// AlarmsChannel.kt's takeRuns and doneRuns.
class DevicePhoneRuns implements PhoneRuns {
  const DevicePhoneRuns();

  static const _channel = MethodChannel('build.didi.ankr/alarms');

  @override
  Future<String?> take() async {
    try {
      return await _channel.invokeMethod<String>('takeRuns');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> done(String taken) async {
    try {
      await _channel.invokeMethod<void>('doneRuns', {'runs': taken});
    } on MissingPluginException {
      // Not on a phone.
    } on PlatformException {
      // Kept on the phone; taken again next time (the PUT is idempotent).
    }
  }
}

/// Moves the phone's kept runs into [outbox]. One move at a time.
class PhoneRunInbox {
  PhoneRunInbox({required this.phone, required this.outbox});

  final PhoneRuns phone;
  final Outbox outbox;
  Future<void>? _moving;

  Future<void> pull() => _moving ??= _move().whenComplete(() => _moving = null);

  Future<void> _move() async {
    final kept = await phone.take();
    if (kept == null) return;
    final Object? list;
    try {
      list = jsonDecode(kept);
    } on FormatException {
      return;
    }
    if (list is! List) return;
    final taken = <Map<String, Object?>>[];
    for (final run in list) {
      if (run is! Map) continue;
      final id = run['id'];
      final day = run['day'];
      final updatedAt = run['updatedAt'];
      final body = run['body'];
      if (id is! String ||
          day is! String ||
          updatedAt is! int ||
          body is! Map) {
        continue;
      }
      await outbox.saveRun(
        runId: id,
        day: day,
        body: Map<String, Object?>.from(body),
        updatedAt: updatedAt,
      );
      taken.add({'id': id, 'updatedAt': updatedAt});
    }
    if (taken.isNotEmpty) await phone.done(jsonEncode(taken));
  }
}
