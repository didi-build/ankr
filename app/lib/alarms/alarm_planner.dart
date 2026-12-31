// Keeps the phone's nudge alarms in step with what the app knows (ADR 0029, decision 7): whenever
// the settings, the routines, today's day, the logs saved here or the sign-in change, it builds the
// nudge list (lib/view/nudge_list.dart) and hands it to the alarm code on the phone (AlarmsChannel.kt), which
// arms an exact alarm for each nudge still to come. A log saved with no signal moves the next alarm
// at once; the alarms ring with the app closed, from the last list handed over. Signing out or
// deleting the account clears them. The planning engine is TodayPlanner.

import 'package:flutter/services.dart';

import '../core/types.dart';
import '../data/routines_on_phone.dart';
import '../data/today_on_phone.dart';
import '../data/today_planner.dart';
import '../view/nudge_list.dart';

/// Hands a nudge list (the JSON of `GET /api/nudges`) to the phone's alarms; null clears them.
typedef NudgeSink = PhoneSink;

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

class AlarmPlanner extends TodayPlanner {
  AlarmPlanner({
    required super.cache,
    required super.api,
    required super.outbox,
    required super.zone,
    required super.signIn,
    required super.clock,
    required super.sink,
  });

  @override
  Object? build(PhoneToday today) => nudgeListFor(
    today.view,
    alerts: today.settings.alerts,
    zone: today.zone,
    cutoffMinutes: today.settings.dayCutoffMinutes,
    clock: FixedClock(today.now),
    pendingCloseAt: today.pendingCloseAt,
    // For when the day starts; the routine planner asks the server for them.
    routines: routinesOnPhone(cache: cache, api: api, outbox: outbox),
  );
}
