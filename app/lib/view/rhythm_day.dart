// My rhythm as the day (ADR 0032, locked 2026-12-21): the day strip's seven days from today, and
// the stops of one of them in time order, each with what it shows and which page a tap opens. Also how the food
// nudges' Alarm / Notification / Quiet maps onto the nudge channels (ADR 0027). Pure, so every
// rule is unit-tested without widgets.

import '../alarms/phone_alarms.dart'
    show AlertChannel, PhonePermission, PhonePerms, permissionsFor;
import '../core/alerts.dart';
import '../core/day_rules.dart' show goingToBedFromMinutes;
import '../core/nudges.dart'
    show firstMealMinutes, morningNudgeAfterWakeMinutes, morningNudgeMinutes;
import '../core/routines.dart';
import '../core/local_time.dart' show addDays;
import 'commitment_setup.dart' show DayAndMinute;
import 'format.dart' show minuteAsClock, monthDay, weekdayName;
import 'rhythm.dart' show hours, minuteClock;
import 'routine_settings.dart' show daysLabel;
import 'next_one.dart';

/// Monday first.
const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// One day on the strip: its key, "Fr", its wake time ("7:45", or "off"), whether a usual
/// commitment is on it (a dot), and whether something just once is (a ring, ADR 0043).
typedef DayChipView = ({
  String day,
  String letters,
  String wake,
  bool commitment,
  bool once,
});

/// The seven days from [today] on.
List<DayChipView> dayStrip(Routines r, String today) => [
  for (var i = 0; i < 7; i++)
    if (addDays(today, i) case final day)
      (
        day: day,
        letters: weekdayName(day).substring(0, 2),
        wake: wakesOn(r, day)
            ? minuteAsClock(wakeMinutesFor(r, day)).time
            : 'off',
        commitment: commitmentsOn(r, day).any((c) => c.date == null),
        once: onceOn(r, day).isNotEmpty,
      ),
];

/// Which page a tap on My rhythm opens.
sealed class StopPage {
  const StopPage();
}

class WakeStop extends StopPage {
  const WakeStop();
  @override
  bool operator ==(Object other) => other is WakeStop;
  @override
  int get hashCode => 1;
}

class CommitmentStop extends StopPage {
  const CommitmentStop(this.id);
  final String id;
  @override
  bool operator ==(Object other) => other is CommitmentStop && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

/// A shared routine's page (ADR 0033), opened from the Routines card.
class RoutineStop extends StopPage {
  const RoutineStop(this.id);
  final String id;
  @override
  bool operator ==(Object other) => other is RoutineStop && other.id == id;
  @override
  int get hashCode => Object.hash(3, id);
}

class FoodStop extends StopPage {
  const FoodStop();
  @override
  bool operator ==(Object other) => other is FoodStop;
  @override
  int get hashCode => 2;
}

/// One stop on the day's timeline. [strong] stops (wake, commitments) get a filled dot. [opens]
/// is null for a stop with no page of its own (going to bed). [routine] marks a stop that is a
/// routine from the Routines card (ADR 0036). [once] marks what is only on this one day, and [off]
/// what usually is but not on this one (ADR 0043). [next] is the next one of it, which can be
/// skipped or given another time (ADR 0049, 0050); null for a stop that can't be.
typedef DayStopView = ({
  String time,
  String name,
  String detail,
  bool strong,
  bool routine,
  StopPage? opens,
  bool once,
  bool off,
  NextOne? next,
});

DayStopView _stop({
  required String time,
  required String name,
  required String detail,
  bool strong = false,
  bool routine = false,
  StopPage? opens,
  bool once = false,
  bool off = false,
  NextOne? next,
}) => (
  time: time,
  name: name,
  detail: detail,
  strong: strong,
  routine: routine,
  opens: opens,
  once: once,
  off: off,
  next: next,
);

/// "Alarm", "Notification", "Quiet"
String styleWord(AlertStyle s) => switch (s) {
  AlertStyle.alarm => 'Alarm',
  AlertStyle.notification => 'Notification',
  AlertStyle.quiet => 'Quiet',
};

/// What a style does, one line under the choice.
String styleHint(AlertStyle s) => switch (s) {
  AlertStyle.alarm =>
    'Full screen, or a banner while you use the phone. Rings until you answer.',
  AlertStyle.notification =>
    'A card in your notification bar. The sound plays once.',
  AlertStyle.quiet => 'Shows on Today only. Nothing rings.',
};

/// "Alarm · Ship's bell", or "Quiet" (sound names only for a style that plays one).
String _howLine(AlertStyle style, String? sound, {required bool paused}) {
  if (paused) return 'Paused';
  if (style == AlertStyle.quiet || sound == null) return styleWord(style);
  return '${styleWord(style)} · $sound';
}

/// The stops of [day], in time order: the wake alarm (or that there is
/// none that day), each commitment's get ready, trip and start, the first meal, the food nudges, going
/// to bed and when nudges stop. [wakeSound], [commitmentSound] and [foodSound] are the phone's
/// sound names (null off a phone). [now] tells whether today's has rung, so the next one is a week on.
List<DayStopView> dayStops(
  Routines r,
  AlertSettings a,
  String day, {
  DayAndMinute? now,
  String? wakeSound,
  String? commitmentSound,
  String? foodSound,
}) {
  final stops = <(int, DayStopView)>[];
  final weekday = isoWeekday(day);
  final wakes = wakesOn(r, day);
  final wakeAt = wakeMinutesFor(r, day);
  final asked = onceWakeMinutes(r, day) != null;
  final clock = now ?? (day: day, minutes: -1);
  final wakeNext = nextWake(r, day, clock);
  final wakeOff = wakeNext != null && !wakes;
  final usual = r.wake.on && appliesOn(r.wake.days, weekday)
      ? 'Usually ${minuteAsClock(wakeMinutesOn(r.wake, weekday)).time}'
      : 'Usually none';
  stops.add((
    wakes || wakeOff ? wakeAt : -1,
    _stop(
      time: wakes || wakeOff ? minuteClock(wakeAt, short: true) : '—',
      name: 'Wake up',
      detail: asked
          ? 'Just this ${weekdayName(day)}. $usual'
          : nextOneLine(wakeNext, day) ??
                (wakes
                    ? _howLine(r.wake.style, wakeSound, paused: r.paused)
                    : 'No wake alarm this day'),
      strong: wakes,
      once: asked || _movedOn(wakeNext, day),
      off: wakeOff,
      opens: const WakeStop(),
      next: wakeNext,
    ),
  ));
  for (final usually in r.commitments) {
    final c = onDay(usually, day);
    final once = c.date != null;
    if (!c.on || (once ? c.date != day : !appliesOn(c.days, weekday))) continue;
    final next = nextCommitment(r, usually, day, clock);
    if (!once && skippedOn(r, c, day)) {
      stops.add((
        c.startMinutes,
        _stop(
          time: minuteClock(c.startMinutes, short: true),
          name: c.name,
          detail: nextOneLine(next, day) ?? 'Not this ${weekdayName(day)}',
          off: true,
          opens: CommitmentStop(c.id),
          next: next,
        ),
      ));
      continue;
    }
    final how = _howLine(c.style, commitmentSound, paused: r.paused);
    final ring = ringMinutes(c);
    if (c.tasks.isNotEmpty) {
      final ready = _getReady(r, c);
      stops.add((
        ring,
        _stop(
          time: minuteClock(ring, short: true),
          name: ready.name,
          detail: once
              ? '${_steps(withoutPrep(c.tasks).length)} · $how'
              : ready.detail,
          routine: ready.routine,
          opens: CommitmentStop(c.id),
          next: next,
        ),
      ));
    }
    if (c.tripMinutes > 0) {
      stops.add((
        leaveMinutes(c),
        _stop(
          time: minuteClock(leaveMinutes(c), short: true),
          name: 'Head out',
          detail: '${c.tripMinutes} min trip',
          opens: CommitmentStop(c.id),
          next: next,
        ),
      ));
    }
    stops.add((
      c.startMinutes,
      _stop(
        time: minuteClock(c.startMinutes, short: true),
        name: c.name,
        detail: once
            ? 'Goes away by itself after'
            : nextOneLine(next, day) ??
                  'Until ${minuteClock(c.endMinutes, short: true)} · $how',
        strong: true,
        once: once || _movedOn(next, day),
        opens: CommitmentStop(c.id),
        next: next,
      ),
    ));
  }
  final food = foodStyle(a);
  final firstMeal = firstMealMinutes(r, day);
  final gap = _hoursWords(a.nudgeAfterMinutes);
  stops.add((
    firstMeal,
    _stop(
      time: minuteClock(firstMeal, short: true),
      name: 'First meal',
      detail: firstMeal == morningNudgeMinutes
          ? 'Then about every $gap'
          : '$morningNudgeAfterWakeMinutes min after waking up, then about every $gap',
      opens: const FoodStop(),
    ),
  ));
  stops.add((
    firstMeal + 1,
    _stop(
      time: 'every ${hours(a.nudgeAfterMinutes).replaceAll(' ', '')}',
      name: 'Food nudges',
      detail: a.nudgesOn
          ? _howLine(
              food,
              food == AlertStyle.alarm ? foodSound : null,
              paused: r.paused,
            )
          : 'Off',
      opens: const FoodStop(),
    ),
  ));
  stops.add((
    goingToBedFromMinutes,
    _stop(
      time: minuteClock(goingToBedFromMinutes, short: true),
      name: 'Going to bed',
      detail: 'Offered from here',
    ),
  ));
  if (a.nudgesOn) {
    // Midnight (0) ends the day, so it sorts last.
    final stop = a.stopAtMinutes == 0 ? 24 * 60 : a.stopAtMinutes;
    stops.add((
      stop,
      _stop(
        time: minuteClock(a.stopAtMinutes, short: true),
        name: 'Nudges stop',
        detail: 'Nothing rings after this',
        opens: const FoodStop(),
      ),
    ));
  }
  // A stable sort: same-minute stops keep the order they were added in.
  final indexed = stops.asMap().entries.toList()
    ..sort((x, y) {
      final d = x.value.$1.compareTo(y.value.$1);
      return d != 0 ? d : x.key.compareTo(y.key);
    });
  return [for (final e in indexed) e.value.$2];
}

/// Whether it is at another time on [day] itself, not only on the next one.
bool _movedOn(NextOne? next, String day) =>
    next != null && next.moved && next.day == day;

String _steps(int n) => '$n ${n == 1 ? 'step' : 'steps'}';

/// The get-ready stop before [c], named after the routine it starts from, so it reads as the same
/// thing as in the Routines card: "Getting ready", "2 steps, and 3 just for Gym". With none it is
/// "Get ready", "5 steps before Gym"; with more than one the detail names them.
({String name, String detail, bool routine}) _getReady(
  Routines r,
  Commitment c,
) {
  final used = [
    for (final x in r.shared)
      if (c.tasks.any((t) => t.link?.routineId == x.id)) x.name,
  ];
  // "Mental preparation" is on every list, so it isn't counted (ADR 0054).
  final tasks = withoutPrep(c.tasks);
  final own = tasks.where((t) => t.link == null).length;
  final rest = own == 0 ? ' before ${c.name}' : ', and $own just for ${c.name}';
  return switch (used) {
    [] => (
      name: 'Get ready',
      detail: '${_steps(own)} before ${c.name}',
      routine: false,
    ),
    [final one] => (
      name: one,
      detail: '${_steps(tasks.length - own)}$rest',
      routine: true,
    ),
    _ => (name: 'Get ready', detail: '${used.join(' + ')}$rest', routine: true),
  };
}

/// "3 hours", "1 hour"
String _hoursWords(int minutes) {
  final h = minutes ~/ 60;
  return minutes % 60 == 0 ? '$h ${h == 1 ? 'hour' : 'hours'}' : hours(minutes);
}

/// A commitment that isn't on the shown day, so it can still be opened: its name and its days
/// ("Mon, Wed, Fri", "No days", or "Off").
typedef OtherCommitment = ({String id, String name, String days});

List<OtherCommitment> otherCommitments(Routines r, int weekday) => [
  for (final c in r.commitments)
    if (c.date == null && (!c.on || !appliesOn(c.days, weekday)))
      (id: c.id, name: c.name, days: c.on ? daysLabel(c.days) : 'Off'),
];

/// Something set just once for a day past the strip: "Dec 31", "Movie", "Thursday at 3:00 pm".
typedef LaterOn = ({String id, String date, String name, String when});

List<LaterOn> laterOn(Routines r, String today) {
  final last = addDays(today, 6);
  final later =
      [
        for (final c in r.commitments)
          if (c.date case final date? when date.compareTo(last) > 0) (date, c),
      ]..sort((a, b) {
        final byDay = a.$1.compareTo(b.$1);
        return byDay != 0
            ? byDay
            : a.$2.startMinutes.compareTo(b.$2.startMinutes);
      });
  return [
    for (final (date, c) in later)
      (
        id: c.id,
        date: monthDay(date),
        name: c.name,
        when: '${weekdayName(date)} at ${minuteClock(c.startMinutes)}',
      ),
  ];
}

// --- Food nudges' style, over the two channels (ADR 0027) --------------------------------------

/// How food nudges reach you, from the channels as saved (they keep their values while Nudges is
/// off): Alarm when alarms are on, else Notification when the bar or the pop-up is, else Quiet.
AlertStyle foodStyle(AlertSettings a) => a.alarms.on
    ? AlertStyle.alarm
    : notificationsOn(a.notifications)
    ? AlertStyle.notification
    : AlertStyle.quiet;

/// The settings after picking [style] for food nudges. Alarm turns alarms on; Notification turns
/// alarms off and the bar on (no pop-up: they're gone, ADR 0031 decision 16); Quiet turns both
/// off and keeps Nudges on, so the nudges still show on Today.
AlertSettings withFoodStyle(AlertSettings a, AlertStyle style) =>
    switch (style) {
      AlertStyle.alarm => setAlarms(a, true),
      AlertStyle.notification => setAlarms(
        setNotificationWay(
          setNotificationWay(a, NotificationWay.bar, true),
          NotificationWay.popup,
          false,
        ),
        false,
      ),
      AlertStyle.quiet => setAlarms(
        setNotifications(a, false),
        false,
      ).copyWith(nudgesOn: a.nudgesOn),
    };

/// The weekday name for a day strip pick: "Monday".
String weekdayFullName(int weekday) => weekdayNames[weekday - 1];

// --- Permissions on the main page -----------------------------------------------------------------

/// What Android must allow for every stop that rings, on any day, in the order My rhythm asks:
/// an alarm-style wake up or commitment needs notifications and the alarm screens; a
/// notification-style one needs notifications; food nudges follow their channels (ADR 0027).
/// Listed on the main page, so after an update resets them they are granted in one place.
/// Empty off a phone ([perms] null), while paused, or when nothing rings.
List<PhonePermission> missingPermissions(
  Routines? r,
  AlertSettings a,
  PhonePerms? perms,
) {
  if (perms == null || (r?.paused ?? false)) return const [];
  final channels = <AlertChannel>{};
  void need(AlertStyle style, {required bool food}) {
    switch (style) {
      case AlertStyle.alarm:
        if (!food) channels.add(AlertChannel.notifications);
        channels.add(AlertChannel.alarms);
      case AlertStyle.notification:
        channels.add(AlertChannel.notifications);
      case AlertStyle.quiet:
        break;
    }
  }

  if (a.nudgesOn) need(foodStyle(a), food: true);
  if (r != null) {
    if (r.wake.on && r.wake.days != 0) need(r.wake.style, food: false);
    for (final c in r.commitments) {
      if (c.on && (c.days != 0 || c.date != null)) need(c.style, food: false);
    }
  }
  return [
    for (final p in PhonePermission.values)
      if (!perms.contains(p.name) &&
          channels.any((ch) => permissionsFor(ch).contains(p)))
        p,
  ];
}
