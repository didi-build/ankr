// My rhythm as the day (ADR 0032, locked 2026-12-21): the day strip's seven days, and the stops of
// one weekday in time order, each with what it shows and which page a tap opens. Also how the food
// nudges' Alarm / Notification / Quiet maps onto the nudge channels (ADR 0027). Pure, so every
// rule is unit-tested without widgets.

import '../alarms/phone_alarms.dart'
    show AlertChannel, PhonePermission, PhonePerms, permissionsFor;
import '../core/alerts.dart';
import '../core/day_rules.dart' show goingToBedFromMinutes;
import '../core/nudges.dart' show morningNudgeMinutes;
import '../core/routines.dart';
import 'format.dart' show minuteAsClock;
import 'rhythm.dart' show hours, minuteClock;
import 'routine_settings.dart' show dayLetters, daysLabel;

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

/// One day on the strip: its letter, its wake time ("7:45", or "off") and whether a commitment
/// is on it (a dot).
typedef DayChipView = ({String letter, String wake, bool commitment});

/// The seven days, Monday first.
List<DayChipView> dayStrip(Routines r) => [
  for (var weekday = 1; weekday <= 7; weekday++)
    (
      letter: dayLetters[weekday - 1],
      wake: r.wake.on && appliesOn(r.wake.days, weekday)
          ? minuteAsClock(wakeMinutesOn(r.wake, weekday)).time
          : 'off',
      commitment: r.commitments.any((c) => c.on && appliesOn(c.days, weekday)),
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
/// routine from the Routines card (ADR 0036).
typedef DayStopView = ({
  String time,
  String name,
  String detail,
  bool strong,
  bool routine,
  StopPage? opens,
});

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

/// The stops of an ISO [weekday] (1 = Monday), in time order: the wake alarm (or that there is
/// none that day), each commitment's get ready and start, the first meal, the food nudges, going
/// to bed and when nudges stop. [wakeSound], [commitmentSound] and [foodSound] are the phone's
/// sound names (null off a phone).
List<DayStopView> dayStops(
  Routines r,
  AlertSettings a,
  int weekday, {
  String? wakeSound,
  String? commitmentSound,
  String? foodSound,
}) {
  final stops = <(int, DayStopView)>[];
  final wakes = r.wake.on && appliesOn(r.wake.days, weekday);
  final wakeAt = wakeMinutesOn(r.wake, weekday);
  stops.add((
    wakes ? wakeAt : -1,
    (
      time: wakes ? minuteClock(wakeAt, short: true) : '—',
      name: 'Wake up',
      detail: wakes
          ? _howLine(r.wake.style, wakeSound, paused: r.paused)
          : 'No wake alarm this day',
      strong: wakes,
      routine: false,
      opens: const WakeStop(),
    ),
  ));
  for (final c in r.commitments) {
    if (!c.on || !appliesOn(c.days, weekday)) continue;
    final ring = ringMinutes(c);
    if (c.tasks.isNotEmpty) {
      final ready = _getReady(r, c);
      stops.add((
        ring,
        (
          time: minuteClock(ring, short: true),
          name: ready.name,
          detail: ready.detail,
          strong: false,
          routine: ready.routine,
          opens: CommitmentStop(c.id),
        ),
      ));
    }
    stops.add((
      c.startMinutes,
      (
        time: minuteClock(c.startMinutes, short: true),
        name: c.name,
        detail:
            'Until ${minuteClock(c.endMinutes, short: true)} · '
            '${_howLine(c.style, commitmentSound, paused: r.paused)}',
        strong: true,
        routine: false,
        opens: CommitmentStop(c.id),
      ),
    ));
  }
  final food = foodStyle(a);
  stops.add((
    morningNudgeMinutes,
    (
      time: minuteClock(morningNudgeMinutes, short: true),
      name: 'First meal',
      detail: 'Then about every ${_hoursWords(a.nudgeAfterMinutes)}',
      strong: false,
      routine: false,
      opens: const FoodStop(),
    ),
  ));
  stops.add((
    morningNudgeMinutes + 1,
    (
      time: 'every ${hours(a.nudgeAfterMinutes).replaceAll(' ', '')}',
      name: 'Food nudges',
      detail: a.nudgesOn
          ? _howLine(
              food,
              food == AlertStyle.alarm ? foodSound : null,
              paused: r.paused,
            )
          : 'Off',
      strong: false,
      routine: false,
      opens: const FoodStop(),
    ),
  ));
  stops.add((
    goingToBedFromMinutes,
    (
      time: minuteClock(goingToBedFromMinutes, short: true),
      name: 'Going to bed',
      detail: 'Offered from here',
      strong: false,
      routine: false,
      opens: null,
    ),
  ));
  if (a.nudgesOn) {
    // Midnight (0) ends the day, so it sorts last.
    final stop = a.stopAtMinutes == 0 ? 24 * 60 : a.stopAtMinutes;
    stops.add((
      stop,
      (
        time: minuteClock(a.stopAtMinutes, short: true),
        name: 'Nudges stop',
        detail: 'Nothing rings after this',
        strong: false,
        routine: false,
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

/// The get-ready stop before [c], named after the routine it starts from, so it reads as the same
/// thing as in the Routines card: "Getting ready", "2 steps, and 3 just for Gym". With none it is
/// "Get ready", "5 steps before Gym"; with more than one the detail names them.
({String name, String detail, bool routine}) _getReady(
  Routines r,
  Commitment c,
) {
  String steps(int n) => '$n ${n == 1 ? 'step' : 'steps'}';
  final used = [
    for (final x in r.shared)
      if (c.tasks.any((t) => t.link?.routineId == x.id)) x.name,
  ];
  final own = c.tasks.where((t) => t.link == null).length;
  final rest = own == 0 ? ' before ${c.name}' : ', and $own just for ${c.name}';
  return switch (used) {
    [] => (
      name: 'Get ready',
      detail: '${steps(own)} before ${c.name}',
      routine: false,
    ),
    [final one] => (
      name: one,
      detail: '${steps(c.tasks.length - own)}$rest',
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
    if (!c.on || !appliesOn(c.days, weekday))
      (id: c.id, name: c.name, days: c.on ? daysLabel(c.days) : 'Off'),
];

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
      if (c.on && c.days != 0) need(c.style, food: false);
    }
  }
  return [
    for (final p in PhonePermission.values)
      if (!perms.contains(p.name) &&
          channels.any((ch) => permissionsFor(ch).contains(p)))
        p,
  ];
}
