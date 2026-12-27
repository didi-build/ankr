// Keeps the phone's routine alarms (the wake alarm and commitment alarms, ADR 0031) in step with
// Settings: whenever the routines, the zone or the sign-in change, it builds the week's plan
// (./routine_plan.dart) and hands it to the alarm code on the phone (AlarmsChannel.kt), which
// arms the next alarm from it. Routines saved with no signal take effect at once. Signing out
// clears the plan. It also asks the server for the routines when the phone has none, or after a
// send made them out of date.

import 'package:flutter/services.dart';

import '../core/alerts.dart' show defaultAlerts, nudgeTiming;
import '../core/local_time.dart';
import '../data/data_cache.dart' show freshMs;
import '../data/queries.dart';
import '../data/routines_on_phone.dart';
import '../data/today_on_phone.dart';
import '../data/today_planner.dart';
import 'routine_plan.dart';

const _channel = MethodChannel('build.didi.ankr/alarms');

/// The phone's alarm code (AlarmsChannel.kt).
Future<void> phoneRoutineSink(String? plan) async {
  try {
    if (plan == null) {
      await _channel.invokeMethod<void>('clearRoutines');
    } else {
      await _channel.invokeMethod<void>('setRoutines', {'plan': plan});
    }
  } on MissingPluginException {
    // Not on a phone (tests, desktop): nothing to arm.
  } on PlatformException {
    // The phone refused the plan; the alarms armed before stay.
  }
}

class RoutinePlanner extends PhonePlanner {
  RoutinePlanner({
    required super.cache,
    required super.api,
    required super.outbox,
    required super.zone,
    required super.signIn,
    required super.clock,
    required super.sink,
  });

  /// When the routines were last asked for: a failed ask leaves the entry stale, and every
  /// change would ask again, so asks are at most one per [freshMs].
  int? _askedAt;

  @override
  Object? buildSignedIn() {
    // Asks when nothing is known or a write made it out of date, not on every change.
    final query = routinesQuery(api);
    final known = cache.peek(query);
    final now = clock.now();
    final asked = _askedAt;
    if ((!known.hasData || known.stale) &&
        (asked == null || now - asked >= freshMs)) {
      _askedAt = now;
      cache.prefetch(query);
    }
    final routines = routinesOnPhone(cache: cache, api: api, outbox: outbox);
    if (routines == null) return null;
    final here = localParts(now, zone.value);
    final today = toDayKey(here.year, here.month, here.day);
    final eaten = todayOnPhone(
      cache: cache,
      api: api,
      outbox: outbox,
      zone: zone.value,
      clock: clock,
    );
    return routinePlanFor(
      routines,
      zone: zone.value,
      now: now,
      runs: runsToday(cache: cache, api: api, outbox: outbox, day: today),
      logs: [...?eaten?.view.entries.map((e) => e.startedAt)],
      gapMs: nudgeTiming(eaten?.settings.alerts ?? defaultAlerts).nudgeAfterMs,
    );
  }
}
