// What the any-time sheet's choices do (ADR 0042), from the + button and from Today: open the list
// on the phone, set it for later today, log that it already happened, or take it off again. A run
// goes through the outbox like any other, so all of it works with no signal; the alarm plan
// (alarms/routine_planner.dart) follows the outbox.

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../app_services.dart';
import '../core/alerts.dart' show nudgeTiming;
import '../core/local_time.dart';
import '../core/routines.dart';
import '../data/models.dart' show DayRun;
import '../data/routines_on_phone.dart';
import '../data/today_on_phone.dart';
import '../ui/any_time_sheet.dart';
import '../view/any_time.dart';
import '../view/commitment_setup.dart' show DayAndMinute;
import '../view/eating.dart';
import '../view/format.dart';
import '../view/routine_day.dart' show instantOf;

/// The calendar day it is now, whose runs and alarms count (the phone rings by the clock).
String calendarDay(AppServices services) {
  final here = localParts(services.clock.now(), services.zone.value);
  return toDayKey(here.year, here.month, here.day);
}

/// [calendarDay], and the minute of it now.
DayAndMinute dayAndMinute(AppServices services) => (
  day: calendarDay(services),
  minutes: localMinuteOfDay(services.clock.now(), services.zone.value),
);

/// Today's runs known on this phone.
List<DayRun> runsNow(AppServices services) => runsToday(
  cache: services.cache,
  api: services.api,
  outbox: services.outbox,
  day: calendarDay(services),
);

/// What was logged today and the usual gap, for which meal lands on a plan (ADR 0047).
DayMeals mealsNow(AppServices services) {
  final zone = services.zone.value;
  final now = services.clock.now();
  final here = localParts(now, zone);
  final day = calendarDay(services);
  final minutes = here.hour * 60 + here.minute;
  final today = todayOnPhone(
    cache: services.cache,
    api: services.api,
    outbox: services.outbox,
    zone: zone,
    clock: services.clock,
  );
  // Before the day has turned, today's meals are all still to come.
  if (today == null || today.view.day != day) {
    return DayMeals(day: day, now: minutes, routines: routinesNow(services));
  }
  return DayMeals.of(
    day,
    today.view.entries,
    zone: zone,
    cutoffMinutes: today.settings.dayCutoffMinutes,
    gapMs: nudgeTiming(today.settings.alerts).nudgeAfterMs,
    now: minutes,
    routines: routinesNow(services),
  );
}

/// The routines known on this phone.
Routines? routinesNow(AppServices services) => routinesOnPhone(
  cache: services.cache,
  api: services.api,
  outbox: services.outbox,
);

/// Starts run [runId]'s list on the phone now and opens it; says so when the phone couldn't. True once
/// it opened.
Future<bool> beginList(
  AppServices services,
  String runId,
  Map<String, Object?> alarm,
) async {
  if (!await services.phoneReady.begin(alarm)) {
    services.edits.tell('The list didn’t open. Try again.');
    return false;
  }
  services.readyRun.value = runId;
  services.runInbox.pull().ignore();
  return true;
}

/// The sheet for something [planned] for later today.
Future<void> openPlanned(
  BuildContext context,
  AppServices services,
  DayRun planned,
) async {
  final once = OnceRun.read(planned);
  if (once == null) return;
  await openAnyTime(
    context,
    services,
    thingOf(planned, once, routinesNow(services)),
    planned: planned,
  );
}

/// Asks how [thing] goes today and does it; [planned] is its run when it is set for later already,
/// which whatever is chosen replaces. True when something was chosen.
Future<bool> openAnyTime(
  BuildContext context,
  AppServices services,
  AnyTimeThing thing, {
  DayRun? planned,
}) async {
  final zone = services.zone.value;
  int minuteNow() {
    final here = localParts(services.clock.now(), zone);
    return here.hour * 60 + here.minute;
  }

  final set = planned == null ? null : startOf(planned);
  final choice = await showAnyTimeSheet(
    context,
    thing: thing,
    ticks: carriedTicks(runsNow(services), before: services.clock.now()),
    nowMinutes: minuteNow(),
    setFor: set == null
        ? null
        : ((set - instantOf(calendarDay(services), 0, zone)) / minuteMs)
              .round(),
  );
  if (choice == null) return false;

  final now = services.clock.now();
  final day = calendarDay(services);
  final runId = planned?.id ?? const Uuid().v4();
  final ticks = carriedTicks(runsNow(services), before: now);
  Future<void> put(Map<String, Object?> body, String text) => services.edits
      .putRun(runId: runId, day: day, body: body, text: text, before: planned);
  switch (choice) {
    case StartNow() when thing.of == OnceOf.other:
      await put(thing.wentBody(now, const {}), '${thing.name} logged');
    case StartNow():
      await beginList(
        services,
        runId,
        thing.alarm(
          runId: runId,
          day: day,
          startAt: now,
          timed: false,
          ticks: ticks,
        ),
      );
    case SetFor(:final minutes):
      await put(
        thing.laterBody(instantOf(day, minutes, zone)),
        '${thing.name} set for ${minuteAsClock(minutes).time}',
      );
    case DoneAt(:final minutes):
      final at = instantOf(day, minutes, zone);
      await put(
        thing.wentBody(at < now ? at : now, ticks),
        '${thing.name} logged',
      );
    case TakeOff():
      if (planned != null) {
        await services.edits.deleteRun(
          planned,
          name: thing.name,
          said: '${thing.name} taken off today',
        );
      }
  }
  return true;
}
