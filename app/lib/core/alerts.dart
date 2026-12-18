// How Ankr reminds you to eat: the nudge timings and the two ways a nudge reaches you, the
// notification and the alarm (ADR 0027, Settings › My rhythm). The Dart twin of src/core/alerts.ts;
// test/fixtures/core-cases.json checks they agree (ADR 0029, decision 6).
//
// The switch rules Didi locked on the Settings canvas (2026-12-17, board C3_Rhythm):
// - Nudges off forces Notifications and Alarms off. Their own values are kept, so Nudges on
//   brings back what they were.
// - Turning Notifications or Alarms on while Nudges is off turns Nudges on.
// - Notifications on turns both the notification bar and the pop-up on. Either can be turned off
//   alone; with both off, Notifications is off. So Notifications is "bar or pop-up", never stored.
// - Keep it pinned belongs to the bar: hidden (and not used) while the bar is off.
//
// Pure: no I/O.

import 'entry_rules.dart';
import 'local_time.dart';

class NotificationPrefs {
  const NotificationPrefs({
    required this.bar,
    required this.pinned,
    required this.popup,
    required this.sound,
    required this.vibrate,
  });

  /// In the notification bar (the shade).
  final bool bar;

  /// Keep the bar's notification pinned (ongoing) until a log or snooze. Only with [bar].
  final bool pinned;

  /// Pop-up (heads-up). While alarms are on, the alarm's large banner shows instead.
  final bool popup;
  final bool sound;
  final bool vibrate;

  NotificationPrefs copyWith({
    bool? bar,
    bool? pinned,
    bool? popup,
    bool? vibrate,
  }) => NotificationPrefs(
    bar: bar ?? this.bar,
    pinned: pinned ?? this.pinned,
    popup: popup ?? this.popup,
    sound: sound,
    vibrate: vibrate ?? this.vibrate,
  );

  Map<String, Object?> toJson() => {
    'bar': bar,
    'pinned': pinned,
    'popup': popup,
    'sound': sound,
    'vibrate': vibrate,
  };
}

class AlarmPrefs {
  const AlarmPrefs({
    required this.on,
    required this.sound,
    required this.vibrate,
    required this.louder,
  });

  final bool on;
  final bool sound;
  final bool vibrate;

  /// Start quiet, then louder.
  final bool louder;

  AlarmPrefs copyWith({bool? on, bool? vibrate, bool? louder}) => AlarmPrefs(
    on: on ?? this.on,
    sound: sound,
    vibrate: vibrate ?? this.vibrate,
    louder: louder ?? this.louder,
  );

  Map<String, Object?> toJson() => {
    'on': on,
    'sound': sound,
    'vibrate': vibrate,
    'louder': louder,
  };
}

/// What is saved. The channels keep their own values while Nudges is off.
class AlertSettings {
  const AlertSettings({
    required this.nudgesOn,
    required this.nudgeAfterMinutes,
    required this.softReminderMinutes,
    required this.stopAtMinutes,
    required this.snoozeMinutes,
    required this.notifications,
    required this.alarms,
  });

  final bool nudgesOn;

  /// The nudge when the next window opens, this long after a log.
  final int nudgeAfterMinutes;

  /// The softer follow-up, this long after a log. Always later than [nudgeAfterMinutes].
  final int softReminderMinutes;

  /// No nudges from this time on (minutes after midnight; 0 is 12:00 am, the day's end).
  final int stopAtMinutes;
  final int snoozeMinutes;
  final NotificationPrefs notifications;
  final AlarmPrefs alarms;

  AlertSettings copyWith({
    bool? nudgesOn,
    int? nudgeAfterMinutes,
    int? softReminderMinutes,
    NotificationPrefs? notifications,
    AlarmPrefs? alarms,
  }) => AlertSettings(
    nudgesOn: nudgesOn ?? this.nudgesOn,
    nudgeAfterMinutes: nudgeAfterMinutes ?? this.nudgeAfterMinutes,
    softReminderMinutes: softReminderMinutes ?? this.softReminderMinutes,
    stopAtMinutes: stopAtMinutes,
    snoozeMinutes: snoozeMinutes,
    notifications: notifications ?? this.notifications,
    alarms: alarms ?? this.alarms,
  );

  /// As `PUT /api/alerts` takes it.
  Map<String, Object?> toJson() => {
    'nudgesOn': nudgesOn,
    'nudgeAfterMinutes': nudgeAfterMinutes,
    'softReminderMinutes': softReminderMinutes,
    'stopAtMinutes': stopAtMinutes,
    'snoozeMinutes': snoozeMinutes,
    'notifications': notifications.toJson(),
    'alarms': alarms.toJson(),
  };
}

/// Today's behaviour before these settings existed: nudges on, ringing as alarms.
const defaultAlerts = AlertSettings(
  nudgesOn: true,
  nudgeAfterMinutes: 180,
  softReminderMinutes: 240,
  stopAtMinutes: 0,
  snoozeMinutes: 30,
  notifications: NotificationPrefs(
    bar: true,
    pinned: false,
    popup: true,
    sound: true,
    vibrate: true,
  ),
  alarms: AlarmPrefs(on: true, sound: true, vibrate: true, louder: true),
);

/// The steppers move by an hour, within these bounds.
const nudgeStepMinutes = 60;
const nudgeAfterMinMinutes = 120;
const softReminderMaxMinutes = 360;

/// Notifications is on when either of its ways is: the bar or the pop-up.
bool notificationsOn(NotificationPrefs n) => n.bar || n.popup;

/// What actually reaches the phone: with Nudges off, both channels are off.
({bool notifications, bool alarms}) effectiveChannels(AlertSettings a) => (
  notifications: a.nudgesOn && notificationsOn(a.notifications),
  alarms: a.nudgesOn && a.alarms.on,
);

AlertSettings setNudges(AlertSettings a, bool on) => a.copyWith(nudgesOn: on);

/// The Notifications switch. On turns the bar and the pop-up on (and Nudges, if it was off); off
/// turns both off.
AlertSettings setNotifications(AlertSettings a, bool on) => a.copyWith(
  nudgesOn: on ? true : a.nudgesOn,
  notifications: a.notifications.copyWith(bar: on, popup: on),
);

enum NotificationWay { bar, popup }

/// The bar or the pop-up alone. Turning one on also turns Nudges on.
AlertSettings setNotificationWay(
  AlertSettings a,
  NotificationWay way,
  bool on,
) => a.copyWith(
  nudgesOn: on ? true : a.nudgesOn,
  notifications: switch (way) {
    NotificationWay.bar => a.notifications.copyWith(bar: on),
    NotificationWay.popup => a.notifications.copyWith(popup: on),
  },
);

/// The Alarms switch. On also turns Nudges on.
AlertSettings setAlarms(AlertSettings a, bool on) => a.copyWith(
  nudgesOn: on ? true : a.nudgesOn,
  alarms: a.alarms.copyWith(on: on),
);

enum TimingStepper { nudgeAfter, softReminder }

/// Moves a stepper by one step ([delta] is -1 or 1). The soft reminder always stays at least a
/// step after the nudge.
AlertSettings stepTiming(AlertSettings a, TimingStepper which, int delta) {
  final move = delta * nudgeStepMinutes;
  if (which == TimingStepper.nudgeAfter) {
    final nudgeAfter = (a.nudgeAfterMinutes + move).clamp(
      nudgeAfterMinMinutes,
      softReminderMaxMinutes - nudgeStepMinutes,
    );
    final softReminder = a.softReminderMinutes > nudgeAfter + nudgeStepMinutes
        ? a.softReminderMinutes
        : nudgeAfter + nudgeStepMinutes;
    return a.copyWith(
      nudgeAfterMinutes: nudgeAfter,
      softReminderMinutes: softReminder,
    );
  }
  final softReminder = (a.softReminderMinutes + move).clamp(
    a.nudgeAfterMinutes + nudgeStepMinutes,
    softReminderMaxMinutes,
  );
  return a.copyWith(softReminderMinutes: softReminder);
}

/// Whether a stepper can move that way.
bool canStep(AlertSettings a, TimingStepper which, int delta) {
  final b = stepTiming(a, which, delta);
  return a.nudgeAfterMinutes != b.nudgeAfterMinutes ||
      a.softReminderMinutes != b.softReminderMinutes;
}

/// The timings in the units the nudge rules plan with.
NudgeTiming nudgeTiming(AlertSettings a) => NudgeTiming(
  nudgeAfterMs: a.nudgeAfterMinutes * minuteMs,
  softReminderMs: a.softReminderMinutes * minuteMs,
  stopAtMinutes: a.stopAtMinutes,
);

final NudgeTiming defaultTiming = nudgeTiming(defaultAlerts);

/// Whole hours, for the nudge's words ("about 3 hours").
int wholeHours(int ms) => (ms / hourMs).round();

/// Reads a saved or sent value, field by field: anything missing or of the wrong kind takes the
/// default, so a newer field never breaks an older app.
AlertSettings alertsFrom(Object? value) {
  final v = value is Map ? value : const {};
  final n = v['notifications'] is Map ? v['notifications'] as Map : const {};
  final al = v['alarms'] is Map ? v['alarms'] as Map : const {};
  const d = defaultAlerts;
  bool b(Object? x, bool fallback) => x is bool ? x : fallback;
  // JSON numbers may arrive as doubles; only whole numbers count, as in the TypeScript.
  int i(Object? x, int fallback) => x is int
      ? x
      : x is double && x == x.roundToDouble() && x.isFinite
      ? x.toInt()
      : fallback;
  return AlertSettings(
    nudgesOn: b(v['nudgesOn'], d.nudgesOn),
    nudgeAfterMinutes: i(v['nudgeAfterMinutes'], d.nudgeAfterMinutes),
    softReminderMinutes: i(v['softReminderMinutes'], d.softReminderMinutes),
    stopAtMinutes: i(v['stopAtMinutes'], d.stopAtMinutes),
    snoozeMinutes: i(v['snoozeMinutes'], d.snoozeMinutes),
    notifications: NotificationPrefs(
      bar: b(n['bar'], d.notifications.bar),
      pinned: b(n['pinned'], d.notifications.pinned),
      popup: b(n['popup'], d.notifications.popup),
      sound: b(n['sound'], d.notifications.sound),
      vibrate: b(n['vibrate'], d.notifications.vibrate),
    ),
    alarms: AlarmPrefs(
      on: b(al['on'], d.alarms.on),
      sound: b(al['sound'], d.alarms.sound),
      vibrate: b(al['vibrate'], d.alarms.vibrate),
      louder: b(al['louder'], d.alarms.louder),
    ),
  );
}

/// Whether the timings make sense: the nudge from 2 h, the soft reminder after it and by 6 h, a
/// stop time within the day and a snooze of 5 to 120 minutes.
bool validTiming(AlertSettings a) =>
    a.nudgeAfterMinutes >= nudgeAfterMinMinutes &&
    a.softReminderMinutes > a.nudgeAfterMinutes &&
    a.softReminderMinutes <= softReminderMaxMinutes &&
    a.stopAtMinutes >= 0 &&
    a.stopAtMinutes < minutesPerDay &&
    a.snoozeMinutes >= 5 &&
    a.snoozeMinutes <= 120;
