// Keeps the phone's nudge alarms in step with what the app knows (ADR 0029, decision 7): whenever
// the settings, today's day, the logs saved here or the sign-in change, it builds the nudge list
// (lib/view/nudge_list.dart) and hands it to the alarm code on the phone (AlarmsChannel.kt), which
// arms an exact alarm for each nudge still to come. A log saved with no signal moves the next alarm
// at once; the alarms ring with the app closed, from the last list handed over. Signing out or
// deleting the account clears them.
//
// It plans only once both the settings and today's day are known (from the server, or kept on the
// phone), so it never rings a morning nudge over logs it hasn't seen.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../auth/sign_in.dart';
import '../core/day_rules.dart';
import '../core/types.dart';
import '../data/api.dart';
import '../data/data_cache.dart';
import '../data/outbox.dart';
import '../data/queries.dart';
import '../view/local_logs.dart';
import '../view/nudge_list.dart';

/// Hands a nudge list (the JSON of `GET /api/nudges`) to the phone's alarms; null clears them.
typedef NudgeSink = Future<void> Function(String? list);

const _channel = MethodChannel('build.didi.ankr/alarms');

/// The phone's alarm code (AlarmsChannel.kt).
Future<void> phoneNudgeSink(String? list) async {
  try {
    if (list == null) {
      await _channel.invokeMethod<void>('clear');
    } else {
      await _channel.invokeMethod<void>('setNudges', {'list': list});
    }
  } on MissingPluginException {
    // Not on a phone (tests, desktop): nothing to arm.
  } on PlatformException {
    // The phone refused the list; the alarms armed before stay.
  }
}

class AlarmPlanner {
  AlarmPlanner({
    required this.cache,
    required this.api,
    required this.outbox,
    required this.zone,
    required this.signIn,
    required this.clock,
    required this.sink,
  });

  final DataCache cache;
  final AnkrApi api;
  final Outbox outbox;
  final ValueListenable<String> zone;
  final SignInFlow signIn;
  final Clock clock;
  final NudgeSink sink;

  /// The last list handed over ('' once cleared), so an unchanged plan isn't sent again.
  String? _sent;
  bool _due = false;

  late final Listenable _sources = Listenable.merge([
    cache,
    outbox,
    zone,
    signIn,
  ]);

  void start() {
    _sources.addListener(_schedule);
    _schedule();
  }

  void dispose() => _sources.removeListener(_schedule);

  /// Plans once per burst of changes.
  void _schedule() {
    if (_due) return;
    _due = true;
    scheduleMicrotask(() {
      _due = false;
      final list = plan();
      if (list == null || list == _sent) return;
      _sent = list;
      unawaited(sink(list.isEmpty ? null : list));
    });
  }

  /// The list to hand over now: '' to clear (signed out), null to leave the alarms as they are
  /// (not enough known yet).
  @visibleForTesting
  String? plan() {
    if (signIn.step != SignInStep.signedIn) return _sent == null ? null : '';
    final settings = cache.peek(settingsQuery(api));
    if (!settings.hasData) return null;
    final known = settings.data!;
    final cutoff = known.dayCutoffMinutes;
    final now = clock.now();
    final here = zone.value;
    final day = dayFor(now, here, cutoff);
    final server = cache.peek(dayQuery(api, day));
    if (!server.hasData) return null;
    final local = [...outbox.delivered, ...outbox.items];
    final merged = withLocalLogs(
      server.data!,
      local: local,
      zone: here,
      cutoffMinutes: cutoff,
    );
    final bed = local
        .whereType<CloseDayItem>()
        .where((item) => item.day == day)
        .firstOrNull;
    return jsonEncode(
      nudgeListFor(
        merged,
        alerts: known.alerts,
        zone: here,
        cutoffMinutes: cutoff,
        clock: FixedClock(now),
        pendingCloseAt: bed?.createdAt,
      ),
    );
  }
}

