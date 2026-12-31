// The nudge list the phone's alarms ring from (ADR 0022, ADR 0029 decision 7), built on the phone
// from what it knows: the day as the server last answered it plus the logs saved here, Going to bed
// still waiting to send, and My rhythm's settings and wake times. The same JSON
// `GET /api/nudges` answers (src/worker/nudges.ts), so the alarm code (NudgeList.java) reads it unchanged. A log saved with
// no signal moves the next alarm at once. Pure.

import '../core/alerts.dart';
import '../core/types.dart';
import '../core/nudges.dart';
import '../core/routines.dart';
import '../data/models.dart';
import 'today.dart' show effectiveClose;

Map<String, Object?> nudgeListFor(
  DayView view, {
  required AlertSettings alerts,
  required String zone,
  required int cutoffMinutes,
  required Clock clock,
  required Routines? routines,
  int? pendingCloseAt,
}) {
  final message = nudgeMessage(
    NudgeInput(
      day: view.day,
      entries: view.entries,
      closed: effectiveClose(view, zone, clock, pendingCloseAt: pendingCloseAt),
      tz: zone,
      cutoffMinutes: cutoffMinutes,
      now: clock.now(),
      timing: nudgeTiming(alerts),
      routines: routines,
    ),
    wholeDay: true,
  );
  // "Pause all alerts" (ADR 0032) reaches the alarm code as Nudges off, which also keeps
  // tomorrow's morning nudge from ringing.
  final ringing = alerts.nudgesOn && !(routines?.paused ?? false);
  return {
    'type': 'ankr.nudges',
    'version': 1,
    'nudges': ringing
        ? [for (final n in message.nudges) n.toJson()]
        : const <Object?>[],
    'tomorrowMorning': message.tomorrowMorning.toJson(),
    'alerts': {
      ...alerts.toJson(),
      'nudgesOn': ringing,
      'notifications': {
        'on': notificationsOn(alerts.notifications),
        ...alerts.notifications.toJson(),
      },
    },
    // Today's log times, earliest first: the knots on the large banner's rope.
    'logs': [for (final e in view.entries) e.startedAt]..sort(),
  };
}
