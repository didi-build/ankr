// How Ankr reminds you to eat: the nudge timings and the two ways a nudge reaches you, the
// notification and the alarm (ADR 0027, Settings › My rhythm). Saved on the server
// (`PUT /api/alerts`), shown on My rhythm, and handed to the Android app inside its nudge list
// (`GET /api/nudges`, `alerts`), which rings with them.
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

import { HOUR_MS, MINUTE_MS } from "./local-time.ts";

export interface NotificationPrefs {
  /** In the notification bar (the shade). */
  bar: boolean;
  /** Keep the bar's notification pinned (ongoing) until a log or snooze. Only with `bar`. */
  pinned: boolean;
  /** Pop-up (heads-up). While alarms are on, the alarm's large banner shows instead. */
  popup: boolean;
  sound: boolean;
  vibrate: boolean;
}

export interface AlarmPrefs {
  on: boolean;
  sound: boolean;
  vibrate: boolean;
  /** Start quiet, then louder. */
  louder: boolean;
}

/** What is saved. The channels keep their own values while Nudges is off. */
export interface AlertSettings {
  nudgesOn: boolean;
  /** The nudge when the next window opens, this long after a log. */
  nudgeAfterMinutes: number;
  /** The softer follow-up, this long after a log. Always later than `nudgeAfterMinutes`. */
  softReminderMinutes: number;
  /** No nudges from this time on (minutes after midnight; 0 is 12:00 am, the day's end). */
  stopAtMinutes: number;
  snoozeMinutes: number;
  notifications: NotificationPrefs;
  alarms: AlarmPrefs;
}

/** Today's behaviour before these settings existed: nudges on, ringing as alarms. */
export const DEFAULT_ALERTS: AlertSettings = {
  nudgesOn: true,
  nudgeAfterMinutes: 180,
  softReminderMinutes: 240,
  stopAtMinutes: 0,
  snoozeMinutes: 30,
  notifications: { bar: true, pinned: false, popup: true, sound: true, vibrate: true },
  alarms: { on: true, sound: true, vibrate: true, louder: true },
};

/** The steppers move by an hour, within these bounds. */
export const NUDGE_STEP_MINUTES = 60;
export const NUDGE_AFTER_MIN_MINUTES = 120;
export const SOFT_REMINDER_MAX_MINUTES = 360;

/** Notifications is on when either of its ways is: the bar or the pop-up. */
export const notificationsOn = (n: NotificationPrefs): boolean => n.bar || n.popup;

/** What actually reaches the phone: with Nudges off, both channels are off. */
export function effectiveChannels(a: AlertSettings): {
  notifications: boolean;
  alarms: boolean;
} {
  return {
    notifications: a.nudgesOn && notificationsOn(a.notifications),
    alarms: a.nudgesOn && a.alarms.on,
  };
}

export function setNudges(a: AlertSettings, on: boolean): AlertSettings {
  return { ...a, nudgesOn: on };
}

/**
 * The Notifications switch. On turns the bar and the pop-up on (and Nudges, if it was off); off
 * turns both off.
 */
export function setNotifications(a: AlertSettings, on: boolean): AlertSettings {
  const notifications = { ...a.notifications, bar: on, popup: on };
  return { ...a, nudgesOn: on ? true : a.nudgesOn, notifications };
}

/** The bar or the pop-up alone. Turning one on also turns Nudges on. */
export function setNotificationWay(
  a: AlertSettings,
  way: "bar" | "popup",
  on: boolean,
): AlertSettings {
  return {
    ...a,
    nudgesOn: on ? true : a.nudgesOn,
    notifications: { ...a.notifications, [way]: on },
  };
}

/** The Alarms switch. On also turns Nudges on. */
export function setAlarms(a: AlertSettings, on: boolean): AlertSettings {
  return {
    ...a,
    nudgesOn: on ? true : a.nudgesOn,
    alarms: { ...a.alarms, on },
  };
}

/** Moves a stepper by one step. The soft reminder always stays at least a step after the nudge. */
export function stepTiming(
  a: AlertSettings,
  which: "nudgeAfter" | "softReminder",
  delta: -1 | 1,
): AlertSettings {
  const move = delta * NUDGE_STEP_MINUTES;
  if (which === "nudgeAfter") {
    const nudgeAfterMinutes = clamp(
      a.nudgeAfterMinutes + move,
      NUDGE_AFTER_MIN_MINUTES,
      SOFT_REMINDER_MAX_MINUTES - NUDGE_STEP_MINUTES,
    );
    const softReminderMinutes = Math.max(
      a.softReminderMinutes,
      nudgeAfterMinutes + NUDGE_STEP_MINUTES,
    );
    return { ...a, nudgeAfterMinutes, softReminderMinutes };
  }
  const softReminderMinutes = clamp(
    a.softReminderMinutes + move,
    a.nudgeAfterMinutes + NUDGE_STEP_MINUTES,
    SOFT_REMINDER_MAX_MINUTES,
  );
  return { ...a, softReminderMinutes };
}

/** Whether a stepper can move that way. */
export function canStep(
  a: AlertSettings,
  which: "nudgeAfter" | "softReminder",
  delta: -1 | 1,
): boolean {
  const b = stepTiming(a, which, delta);
  return (
    a.nudgeAfterMinutes !== b.nudgeAfterMinutes ||
    a.softReminderMinutes !== b.softReminderMinutes
  );
}

const clamp = (n: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, n));

/** The timings in the units src/core/nudges.ts plans with. */
export interface NudgeTiming {
  nudgeAfterMs: number;
  softReminderMs: number;
  stopAtMinutes: number;
}

export function nudgeTiming(a: AlertSettings): NudgeTiming {
  return {
    nudgeAfterMs: a.nudgeAfterMinutes * MINUTE_MS,
    softReminderMs: a.softReminderMinutes * MINUTE_MS,
    stopAtMinutes: a.stopAtMinutes,
  };
}

export const DEFAULT_TIMING: NudgeTiming = nudgeTiming(DEFAULT_ALERTS);

/** Whole hours, for the nudge's words ("about 3 hours"). */
export const wholeHours = (ms: number) => Math.round(ms / HOUR_MS);

/**
 * Reads a saved or sent value, field by field: anything missing or of the wrong kind takes the
 * default, so a newer field never breaks an older row. Throws only on what can't be an object.
 */
export function alertsFrom(value: unknown): AlertSettings {
  const v = isObject(value) ? value : {};
  const n = isObject(v.notifications) ? v.notifications : {};
  const al = isObject(v.alarms) ? v.alarms : {};
  const d = DEFAULT_ALERTS;
  return {
    nudgesOn: bool(v.nudgesOn, d.nudgesOn),
    nudgeAfterMinutes: int(v.nudgeAfterMinutes, d.nudgeAfterMinutes),
    softReminderMinutes: int(v.softReminderMinutes, d.softReminderMinutes),
    stopAtMinutes: int(v.stopAtMinutes, d.stopAtMinutes),
    snoozeMinutes: int(v.snoozeMinutes, d.snoozeMinutes),
    notifications: {
      bar: bool(n.bar, d.notifications.bar),
      pinned: bool(n.pinned, d.notifications.pinned),
      popup: bool(n.popup, d.notifications.popup),
      sound: bool(n.sound, d.notifications.sound),
      vibrate: bool(n.vibrate, d.notifications.vibrate),
    },
    alarms: {
      on: bool(al.on, d.alarms.on),
      sound: bool(al.sound, d.alarms.sound),
      vibrate: bool(al.vibrate, d.alarms.vibrate),
      louder: bool(al.louder, d.alarms.louder),
    },
  };
}

/**
 * Whether the timings make sense: the nudge from 2 h, the soft reminder after it and by 6 h,
 * whole minutes, a stop time within the day and a snooze of 5 to 120 minutes.
 */
export function validTiming(a: AlertSettings): boolean {
  const whole = [
    a.nudgeAfterMinutes,
    a.softReminderMinutes,
    a.stopAtMinutes,
    a.snoozeMinutes,
  ].every(Number.isInteger);
  return (
    whole &&
    a.nudgeAfterMinutes >= NUDGE_AFTER_MIN_MINUTES &&
    a.softReminderMinutes > a.nudgeAfterMinutes &&
    a.softReminderMinutes <= SOFT_REMINDER_MAX_MINUTES &&
    a.stopAtMinutes >= 0 &&
    a.stopAtMinutes < 24 * 60 &&
    a.snoozeMinutes >= 5 &&
    a.snoozeMinutes <= 120
  );
}

/** As the app and the page receive it: `notifications.on` is spelled out for the app. */
export function alertsView(a: AlertSettings) {
  return {
    ...a,
    notifications: { on: notificationsOn(a.notifications), ...a.notifications },
    alarms: { ...a.alarms },
  };
}

export type AlertsView = ReturnType<typeof alertsView>;

function isObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}
const bool = (v: unknown, fallback: boolean) => (typeof v === "boolean" ? v : fallback);
const int = (v: unknown, fallback: number) =>
  typeof v === "number" && Number.isInteger(v) ? v : fallback;
