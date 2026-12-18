// My rhythm's switches and steppers as the screen shows them, and what a tap changes (the web's
// src/app/view/rhythm.ts, ADR 0027). The rules are lib/core/alerts.dart. This file adds the
// Android permission step: turning a channel on without the permission it needs asks Android
// first, and a channel that is on but lost its permission says so. Pure.

import '../alarms/phone_alarms.dart';
import '../core/alerts.dart';
import 'format.dart';

/// A switch on My rhythm that the person can flip.
enum RhythmSwitch {
  nudges,
  notifications,
  bar,
  pinned,
  popup,
  notificationVibrate,
  alarms,
  alarmVibrate,
  louder,
}

/// One stepper: its words and whether each button can still move it.
typedef StepperView = ({String value, bool atLeast, bool atMost});

/// What My rhythm shows for [AlertSettings]. A channel shows off while Nudges is off. [perms] is
/// what Android allows (null off a phone: no permission lines).
class RhythmView {
  RhythmView(AlertSettings a, {PhonePerms? perms})
    : notificationsNeedPermission = _missing(
        a,
        perms,
        AlertChannel.notifications,
      ),
      alarmsNeedPermission = _missing(a, perms, AlertChannel.alarms),
      nudges = a.nudgesOn,
      notifications = effectiveChannels(a).notifications,
      bar = a.notifications.bar,
      pinned = a.notifications.pinned,
      popup = a.notifications.popup,
      notificationVibrate = a.notifications.vibrate,
      alarms = effectiveChannels(a).alarms,
      alarmVibrate = a.alarms.vibrate,
      louder = a.alarms.louder,
      nudgeAfter = _stepper(a, TimingStepper.nudgeAfter, a.nudgeAfterMinutes),
      softReminder = _stepper(
        a,
        TimingStepper.softReminder,
        a.softReminderMinutes,
      ),
      stopNudgesAt = minuteClock(a.stopAtMinutes),
      snoozeFor = '${a.snoozeMinutes} min';

  /// On, but Android took its permission away: a Grant permission line shows under it.
  final bool notificationsNeedPermission;
  final bool alarmsNeedPermission;

  final bool nudges;
  final bool notifications;
  final bool bar;
  final bool pinned;
  final bool popup;
  final bool notificationVibrate;
  final bool alarms;
  final bool alarmVibrate;
  final bool louder;
  final StepperView nudgeAfter;
  final StepperView softReminder;

  /// "12:00 am"
  final String stopNudgesAt;

  /// "30 min"
  final String snoozeFor;

  String get nudgesNote => nudges
      ? 'The plan behind every reminder: when it comes, the softer one after, and how long a snooze lasts.'
      : 'Off: no reminders. Your rhythm still shows on Today.';

  String get notificationsNote {
    if (notifications) {
      return 'Turning Notifications on turns both on. Turn either one off on its own.';
    }
    if (!nudges) return 'Off because nudges are off.';
    return alarms
        ? 'Off: no banners. Alarms still ring.'
        : 'Off: nothing in your notification bar or as a pop-up.';
  }

  String get popupHint => alarms
      ? 'While alarms are on, the alarm’s large banner shows instead.'
      : 'Slides down over the app you are using.';

  String get alarmsNote {
    if (alarms) {
      return 'Locked phone: the full anchor screen. In use: a large banner over the app. Turning Alarms on asks to display over other apps.';
    }
    if (!nudges) return 'Off because nudges are off.';
    return notifications
        ? 'Off: nudges come as a banner only.'
        : 'Off: nudges don’t ring.';
  }

  static bool _missing(
    AlertSettings a,
    PhonePerms? perms,
    AlertChannel channel,
  ) {
    if (perms == null) return false;
    final on = effectiveChannels(a);
    final isOn = channel == AlertChannel.notifications
        ? on.notifications
        : on.alarms;
    return isOn && !channelAllowed(perms, channel);
  }

  static StepperView _stepper(
    AlertSettings a,
    TimingStepper which,
    int minutes,
  ) => (
    value: hours(minutes),
    atLeast: !canStep(a, which, -1),
    atMost: !canStep(a, which, 1),
  );
}

/// "3 h", "2 h 30 min"
String hours(int minutes) => minutes % 60 == 0
    ? '${minutes ~/ 60} h'
    : '${minutes ~/ 60} h ${minutes % 60} min';

/// A minute of the day as the settings show it: "5:00 am"; with [short], a time on the hour drops
/// its minutes ("9 pm").
String minuteClock(int minuteOfDay, {bool short = false}) {
  final (:time, :period) = minuteAsClock(minuteOfDay);
  return '${short ? time.replaceFirst(RegExp(r':00$'), '') : time} $period';
}

/// The settings after tapping [which], as the screen shows it now.
AlertSettings toggled(AlertSettings a, RhythmSwitch which) {
  final shown = RhythmView(a);
  final n = a.notifications;
  return switch (which) {
    RhythmSwitch.nudges => setNudges(a, !a.nudgesOn),
    RhythmSwitch.notifications => setNotifications(a, !shown.notifications),
    RhythmSwitch.bar => setNotificationWay(a, NotificationWay.bar, !n.bar),
    RhythmSwitch.popup => setNotificationWay(
      a,
      NotificationWay.popup,
      !n.popup,
    ),
    RhythmSwitch.pinned => a.copyWith(
      notifications: n.copyWith(pinned: !n.pinned),
    ),
    RhythmSwitch.notificationVibrate => a.copyWith(
      notifications: n.copyWith(vibrate: !n.vibrate),
    ),
    RhythmSwitch.alarms => setAlarms(a, !shown.alarms),
    RhythmSwitch.alarmVibrate => a.copyWith(
      alarms: a.alarms.copyWith(vibrate: !a.alarms.vibrate),
    ),
    RhythmSwitch.louder => a.copyWith(
      alarms: a.alarms.copyWith(louder: !a.alarms.louder),
    ),
  };
}

/// The channel to ask Android for before tapping [which] can take effect, or null: only on a
/// phone (when [perms] is known), and only when the tap turns that channel on.
AlertChannel? permissionToAsk(
  AlertSettings a,
  RhythmSwitch which,
  PhonePerms? perms,
) {
  if (perms == null) return null;
  final before = effectiveChannels(a);
  final after = effectiveChannels(toggled(a, which));
  if (!before.notifications &&
      after.notifications &&
      !channelAllowed(perms, AlertChannel.notifications)) {
    return AlertChannel.notifications;
  }
  if (!before.alarms &&
      after.alarms &&
      !channelAllowed(perms, AlertChannel.alarms)) {
    return AlertChannel.alarms;
  }
  return null;
}
