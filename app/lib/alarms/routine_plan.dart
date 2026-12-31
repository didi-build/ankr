// The routine alarm plan the phone arms from (ADR 0031): every wake alarm and commitment alarm in
// the next week, as instants, with what each alarm screen shows. The phone's alarm code keeps the
// last plan it was given, so the alarms ring with the app closed and come back after a reboot; the
// app hands over a new plan whenever the routines, the zone or the sign-in change.
//
// The day's runs join in (ADR 0042): something set for later today rings from its own run, a step
// already ticked today is handed over as done, and a commitment already been to doesn't ring.
//
// Something set just once (ADR 0043) rings on its own day only, and changes that day's wake alarm and
// gym. `leaveAt` is when to head out, on an alarm with a trip.
//
// Pure: no I/O. The rules (ring time, which days) are lib/core/routines.dart.

import '../core/entry_rules.dart' show nextWindowOpensAfterMs;
import '../core/local_time.dart';
import '../core/nudges.dart' show firstMealMinutes;
import '../core/routines.dart';
import '../data/models.dart' show DayRun;
import '../view/any_time.dart';

/// How many days ahead the plan reaches. The app replans whenever it opens, so a week covers a
/// phone left alone for days.
const planDays = 7;

/// The JSON plan for [routines] from [now] in [zone]: alarms still to come, soonest first. [runs]
/// are today's, the newest copy of each. Food logged at one of [logs] less than [gapMs] before an alarm
/// is that list's meal, already eaten (ADR 0047).
Map<String, Object?> routinePlanFor(
  Routines routines, {
  required String zone,
  required int now,
  List<DayRun> runs = const [],
  Iterable<int> logs = const [],
  int gapMs = nextWindowOpensAfterMs,
}) {
  final here = localParts(now, zone);
  final today = toDayKey(here.year, here.month, here.day);
  final ticks = carriedTicks(runs, before: now);
  int instant(String day, int minutes) {
    final d = parseDayKey(day);
    return zonedTimeToUtc(
      LocalParts(
        year: d.year,
        month: d.month,
        day: d.day,
        hour: minutes ~/ 60,
        minute: minutes % 60,
      ),
      zone,
    );
  }

  final alarms = <Map<String, Object?>>[];
  final beenTo = <String>{};
  for (final run in runs) {
    final once = OnceRun.read(run);
    if (once == null || run.deleted) continue;
    switch (onceState(run, once, now)) {
      case OnceState.there when once.of == OnceOf.commitment:
        beenTo.add(run.body['commitmentId']! as String);
      // Kept once its start has passed too: it may be ringing or snoozed.
      case OnceState.planned when once.timed:
        alarms.add(
          thingOf(run, once, routines).alarm(
            runId: run.id,
            day: run.day,
            startAt: startOf(run)!,
            timed: true,
            ticks: ticks,
          ),
        );
      default:
    }
  }
  for (var i = 0; i < planDays; i++) {
    final day = addDays(today, i);
    final commitments = [
      for (final c in commitmentsOn(routines, day))
        (
          c: c,
          ringAt: instant(day, ringMinutes(c)),
          startAt: instant(day, c.startMinutes),
          leaveAt: c.tripMinutes == 0 ? null : instant(day, leaveMinutes(c)),
          endAt: instant(day, c.endMinutes),
        ),
    ];
    // A quiet stop, or everything while paused, shows on Today but never rings (ADR 0032).
    // Asked for on one day (ADR 0043), it is an alarm there whatever the usual one does.
    final wakeStyle =
        onceWakeMinutes(routines, day) != null &&
            routines.wake.style == AlertStyle.quiet
        ? AlertStyle.alarm
        : routines.wake.style;
    if (wakesOn(routines, day) && rings(routines, wakeStyle)) {
      final at = instant(day, wakeMinutesFor(routines, day));
      if (at > now) {
        alarms.add({
          'kind': 'wake',
          'day': day,
          'at': at,
          'style': wakeStyle.name,
          'vibrate': routines.wake.vibrate,
          // The cards under the sun: what's coming up today, from the wake time on.
          'coming': [
            for (final x in commitments)
              if (x.startAt > at) {'name': x.c.name, 'at': x.startAt},
          ],
          'breakfastAt': instant(day, firstMealMinutes(routines, day)),
        });
      }
    }
    for (final x in commitments) {
      // Still to start: kept even when the ring time has passed (set close to the start, or the
      // plan arrived late), so the phone rings straight away instead of skipping it.
      if (x.startAt <= now || !rings(routines, x.c.style)) continue;
      if (i == 0 && beenTo.contains(x.c.id)) continue;
      // Something set just once later that day, to be home in time for.
      final after = x.c.date != null
          ? null
          : commitments
                .where((o) => o.c.date != null && o.startAt >= x.endAt)
                .firstOrNull;
      alarms.add({
        'kind': 'commitment',
        'id': x.c.id,
        'name': x.c.name,
        'day': day,
        'at': x.ringAt,
        'style': x.c.style.name,
        'vibrate': x.c.vibrate,
        'startAt': x.startAt,
        'endAt': x.endAt,
        'leaveAt': ?x.leaveAt,
        if (x.c.date != null) 'oneTime': true,
        if (after != null) 'homeBy': {'name': after.c.name, 'at': after.ringAt},
        'tasks': tasksWithTicks(
          x.c.tasks,
          i > 0
              ? const {}
              : x.c.date == null
              ? ticks
              : sameSteps(x.c.tasks, runs, before: now),
          ateAt: logs
              .where((at) => at <= now && at > x.ringAt - gapMs)
              .fold(null, (last, at) => last == null || at > last ? at : last),
        ),
      });
    }
  }
  // Soonest first; at the same minute the wake alarm goes first.
  alarms.sort((a, b) {
    final byTime = (a['at']! as int).compareTo(b['at']! as int);
    return byTime != 0 ? byTime : (a['kind'] == 'wake' ? -1 : 1);
  });
  return {
    'type': 'ankr.routines',
    'zone': zone,
    'snoozes': snoozeLadder,
    'stillUpAfterMinutes': stillUpAfterMinutes,
    'stillUpWaitMinutes': stillUpWaitMinutes,
    'alarms': alarms,
  };
}

/// How soon a test alarm rings after the tap.
const testAlarmDelayMs = 10000;

/// A test of commitment [c] (Settings › My rhythm › Test alarm): the alarm the plan would hand
/// over, moved so it rings [testAlarmDelayMs] from [now] with the start as far after as its tasks
/// and buffer. `test` keeps the phone from saving it as a run (history stays real) and from
/// counting it as today's ring.
Map<String, Object?> testAlarmFor(
  Commitment c, {
  required String zone,
  required int now,
}) {
  final here = localParts(now, zone);
  final at = now + testAlarmDelayMs;
  final startAt = at + (c.startMinutes - ringMinutes(c)) * 60000;
  return {
    'kind': 'commitment',
    'id': c.id,
    'name': c.name,
    'day': toDayKey(here.year, here.month, here.day),
    'at': at,
    // A test rings the way the commitment would; a quiet one still rings, as an alarm.
    'style': c.style == AlertStyle.quiet ? AlertStyle.alarm.name : c.style.name,
    'vibrate': c.vibrate,
    'startAt': startAt,
    'endAt': startAt + (c.endMinutes - c.startMinutes) * 60000,
    if (c.tripMinutes != 0)
      'leaveAt': at + (leaveMinutes(c) - ringMinutes(c)) * 60000,
    if (c.date != null) 'oneTime': true,
    'tasks': [for (final t in c.tasks) t.toJson()],
    'test': true,
  };
}
