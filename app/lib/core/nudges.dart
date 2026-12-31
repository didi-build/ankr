// When Ankr nudges you to eat, and what the nudge says (ADR 0022). The Dart twin of
// src/core/nudges.ts; test/fixtures/core-cases.json checks they agree (ADR 0029, decision 6).
// Today uses [planNudges] to say when the next nudge comes, and the alarms are planned from
// [nudgeMessage]'s list, so the two never disagree.
//
// The rules Didi settled on the nudges canvas (2026-12-15):
// - Morning: one nudge at 9:30 if nothing is logged yet, or 30 minutes after waking up on a day
//   that starts later (ADR 0053). The only nudge set by the clock.
// - After a log: a nudge when the next window opens (+3 h), a follow-up at +4 h, then a long-gap
//   nudge every hour from +5 h, firmer each time. Logging anything starts over from that log.
// - Each nudge can be snoozed once, by 30 minutes; a snooze never holds back the next nudge.
// - Buttons: Log food, plus In 30 min; Going to bed replaces In 30 min once the dinner window has
//   ended (9:30 pm).
// - No nudges once the day is closed (Going to bed, or its midnight auto-close).
//
// Pure: time comes in as UTC ms; no I/O.

import 'dart:math';

import 'alerts.dart';
import 'day_rules.dart';
import 'entry_rules.dart';
import 'local_time.dart';
import 'routines.dart';
import 'types.dart';

/// The morning nudge, when nothing is logged yet: 9:30, the ideal day's first meal.
const morningNudgeMinutes = 9 * 60 + 30;

/// On a day that starts later, the morning nudge waits this long after waking up (ADR 0053).
const morningNudgeAfterWakeMinutes = 30;

/// When the first meal is due on a day woken up to at [wakeMinutes] (null: no wake alarm).
int firstMealAfter(int? wakeMinutes) {
  if (wakeMinutes == null) return morningNudgeMinutes;
  final awake = wakeMinutes + morningNudgeAfterWakeMinutes;
  // Never past midnight, where the day ends.
  return min(max(morningNudgeMinutes, awake), 24 * 60 - 1);
}

/// When the first meal is due on [day], in minutes after midnight.
int firstMealMinutes(Routines? routines, DayKey day) => firstMealAfter(
  routines != null && wakesOn(routines, day)
      ? wakeMinutesFor(routines, day)
      : null,
);

/// Long-gap nudges start an hour after the soft reminder, then come every hour.
const longGapAfterSoftMs = hourMs;
const snoozeMs = 30 * minuteMs;

enum NudgeKind {
  morning('morning'),
  window('window'),
  followUp('follow-up'),
  longGap('long-gap');

  const NudgeKind(this.id);

  /// As src/core spells it, in nudge ids.
  final String id;
}

/// The buttons, in order: [log] opens Log food, [snooze] is In 30 min, [bed] is Going to bed.
enum NudgeAction { log, snooze, bed }

class Nudge {
  const Nudge({
    required this.id,
    required this.kind,
    required this.dueAt,
    required this.title,
    required this.body,
    required this.actions,
  });

  /// Names this nudge within its day, such as `window:<entry id>` or `long-gap:<entry id>:6`.
  final String id;
  final NudgeKind kind;

  /// UTC ms the nudge was first due.
  final int dueAt;
  final String title;
  final String body;
  final List<NudgeAction> actions;
}

class NudgeInput {
  const NudgeInput({
    required this.day,
    required this.entries,
    required this.closed,
    required this.tz,
    required this.cutoffMinutes,
    required this.now,
    this.timing,
    this.routines,
  });

  final DayKey day;

  /// The day's entries, any order.
  final List<TimedEntry> entries;
  final ClosedDay? closed;

  /// The person's time zone now, for the morning nudge and the end of the day.
  final String tz;
  final int cutoffMinutes;
  final int now;

  /// Settings › Nudges (ADR 0027). Absent: the defaults, 3 h, 4 h and 12:00 am.
  final NudgeTiming? timing;

  /// Settings › My rhythm, for when each day starts. Absent: not known, so 9:30.
  final Routines? routines;

  NudgeInput _forDay(DayKey day) => NudgeInput(
    day: day,
    entries: const [],
    closed: null,
    tz: tz,
    cutoffMinutes: cutoffMinutes,
    now: now,
    timing: timing,
    routines: routines,
  );
}

/// What is due now, and when the next nudge comes.
typedef NudgePlan = ({Nudge? current, int? nextAt});

typedef _Slot = ({String id, NudgeKind kind, int dueAt, int hours});

/// A time a nudge would be due, standing in as the next entry to name it.
class _At implements TimedEntry {
  const _At(this.startedAt, this.tz);

  @override
  String get id => '';
  @override
  final int startedAt;
  @override
  final String tz;
}

/// The day's nudge times, earliest first, up to (not including) the day's end.
List<_Slot> _slots(NudgeInput input, int endsAt) {
  final entries = sortEntries(input.entries);
  if (entries.isEmpty) {
    final d = parseDayKey(input.day);
    final minutes = firstMealMinutes(input.routines, input.day);
    final dueAt = zonedTimeToUtc(
      LocalParts(
        year: d.year,
        month: d.month,
        day: d.day,
        hour: minutes ~/ 60,
        minute: minutes % 60,
      ),
      input.tz,
    );
    return [
      if (dueAt < endsAt)
        (id: 'morning', kind: NudgeKind.morning, dueAt: dueAt, hours: 0),
    ];
  }
  final last = entries.last;
  final from = last.startedAt;
  final timing = input.timing ?? defaultTiming;
  final out = <_Slot>[
    (
      id: 'window:${last.id}',
      kind: NudgeKind.window,
      dueAt: from + timing.nudgeAfterMs,
      hours: wholeHours(timing.nudgeAfterMs),
    ),
    (
      id: 'follow-up:${last.id}',
      kind: NudgeKind.followUp,
      dueAt: from + timing.softReminderMs,
      hours: wholeHours(timing.softReminderMs),
    ),
  ];
  for (
    var hours = wholeHours(timing.softReminderMs + longGapAfterSoftMs);
    from + hours * hourMs < endsAt;
    hours++
  ) {
    out.add((
      id: 'long-gap:${last.id}:$hours',
      kind: NudgeKind.longGap,
      dueAt: from + hours * hourMs,
      hours: hours,
    ));
  }
  return out.where((slot) => slot.dueAt < endsAt).toList();
}

/// When the day's nudges end: at Going to bed (or the midnight auto-close), or earlier at
/// Settings' "Stop nudges at". A stop time before the day cutoff (1 am with a 5 am cutoff) is that
/// night's.
int nudgesEndAt(NudgeInput input) {
  final dayEnd = input.closed?.closedAt ?? autoCloseAt(input.day, input.tz);
  final stopAt = (input.timing ?? defaultTiming).stopAtMinutes;
  if (stopAt == 0) return dayEnd;
  final date = parseDayKey(
    stopAt < input.cutoffMinutes ? addDays(input.day, 1) : input.day,
  );
  final stop = zonedTimeToUtc(
    LocalParts(
      year: date.year,
      month: date.month,
      day: date.day,
      hour: stopAt ~/ 60,
      minute: stopAt % 60,
    ),
    input.tz,
  );
  return dayEnd < stop ? dayEnd : stop;
}

/// What is due now, and when the next nudge comes.
NudgePlan planNudges(NudgeInput input) {
  final endsAt = nudgesEndAt(input);
  if (input.now >= endsAt) return (current: null, nextAt: null);
  final all = _slots(input, endsAt);
  final due = all.where((slot) => slot.dueAt <= input.now).lastOrNull;
  final upcoming = all
      .where((slot) => slot.dueAt > input.now)
      .firstOrNull
      ?.dueAt;
  return (current: due == null ? null : _worded(due, input), nextAt: upcoming);
}

/// "3 hours", "1 hour".
String _hoursWord(int hours) => hours == 1 ? '1 hour' : '$hours hours';

/// "lunch", "an afternoon snack": a name as it reads after "Time for".
String _asFood(EntryName name) {
  final lower = name.label.toLowerCase();
  if (name == EntryName.breakfast ||
      name == EntryName.lunch ||
      name == EntryName.dinner) {
    return lower;
  }
  return RegExp('^[aeiou]').hasMatch(lower) ? 'an $lower' : 'a $lower';
}

Nudge _worded(_Slot slot, NudgeInput input) {
  final entries = sortEntries(input.entries);
  final names = nameEntries(entries, input.cutoffMinutes);
  final coming = nameEntries([
    ...entries,
    _At(slot.dueAt, input.tz),
  ], input.cutoffMinutes).last;
  final since = names.isEmpty ? '' : names.last.label.toLowerCase();
  // Going to bed is offered from the end of the dinner window, judged at the nudge's own time.
  final evening =
      minutesIntoDay(slot.dueAt, input.tz, input.cutoffMinutes) >=
      dinnerEndsMinutes;
  final actions = [
    NudgeAction.log,
    if (evening) NudgeAction.bed else NudgeAction.snooze,
  ];
  final hours = _hoursWord(slot.hours);

  final (title, body) = switch (slot.kind) {
    NudgeKind.morning => (
      'Time for ${_asFood(coming)}',
      coming == EntryName.breakfast
          ? 'Good morning. Eat something to start your day on track.'
          : 'Eat something to start your day on track.',
    ),
    NudgeKind.window => (
      evening ? 'Time for ${_asFood(coming)}?' : 'Time for ${_asFood(coming)}',
      evening
          ? "It's been about $hours since $since. Eat something, or heading to bed?"
          : "It's been about $hours since $since. Eat something to stay on track.",
    ),
    NudgeKind.followUp => (
      'Still time for ${_asFood(coming)}',
      "It's been about $hours since $since. Even a snack helps you stay on track.",
    ),
    NudgeKind.longGap when slot.hours == 5 => (
      'Time to eat',
      "It's been 5 hours since $since. Your body needs fuel to stay steady.",
    ),
    NudgeKind.longGap when slot.hours == 6 => (
      'Please eat something soon',
      '6 hours since $since. Even something small counts right now.',
    ),
    NudgeKind.longGap => (
      "Let's eat now",
      "It's been ${slot.hours} hours. Grab whatever's easiest, then snap it.",
    ),
  };
  return Nudge(
    id: slot.id,
    kind: slot.kind,
    dueAt: slot.dueAt,
    title: title,
    body: body,
    actions: actions,
  );
}

/// One nudge for the alarms to ring at [at] (UTC ms).
class ScheduledNudge {
  const ScheduledNudge({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.actions,
    required this.since,
  });

  final String id;
  final int at;
  final String title;
  final String body;

  /// The buttons. [NudgeAction.snooze] (In 30 min) works once.
  final List<NudgeAction> actions;

  /// The log the nudge counts from, so the full-screen alert can show the live gap and its rail.
  /// Null for the morning nudge, which comes before any log.
  final ({int at, EntryName name})? since;

  /// As src/core/nudges.ts `ScheduledNudge` (and `GET /api/nudges`) spells it.
  Map<String, Object?> toJson() => {
    'id': id,
    'at': at,
    'title': title,
    'body': body,
    'actions': [for (final a in actions) a.name],
    'since': since == null
        ? null
        : {'at': since!.at, 'name': since!.name.label},
  };
}

/// The nudge list the alarms ring from (ADR 0022, version 1): every nudge still to come today,
/// earliest first, and the next day's morning nudge, rung only if no new list replaces this
/// one first. With [wholeDay], the day's past nudges stay in it too, so the list changes only when
/// a log, Going to bed or a new day changes the plan.
({List<ScheduledNudge> nudges, ScheduledNudge tomorrowMorning}) nudgeMessage(
  NudgeInput input, {
  bool wholeDay = false,
}) {
  final tomorrow = addDays(input.day, 1);
  final endsAt = nudgesEndAt(input);
  final nudges = input.now >= endsAt
      ? <ScheduledNudge>[]
      : [
          for (final slot in _slots(input, endsAt))
            if (wholeDay || slot.dueAt > input.now)
              _toRing(slot, input, input.day),
        ];
  final next = input._forDay(tomorrow);
  final morning = _slots(next, autoCloseAt(tomorrow, input.tz)).first;
  return (nudges: nudges, tomorrowMorning: _toRing(morning, next, tomorrow));
}

ScheduledNudge _toRing(_Slot slot, NudgeInput input, DayKey day) {
  final nudge = _worded(slot, input);
  final entries = sortEntries(input.entries);
  return ScheduledNudge(
    id: '$day:${nudge.id}',
    at: slot.dueAt,
    title: nudge.title,
    body: nudge.body,
    actions: nudge.actions,
    since: entries.isEmpty
        ? null
        : (
            at: entries.last.startedAt,
            name: nameEntries(entries, input.cutoffMinutes).last,
          ),
  );
}
