// My rhythm's switches and steppers as the screen shows them, and what a tap changes (ADR 0027).
// The rules are src/core/alerts.ts; this file adds the Android permission step: turning a channel
// on inside the Android app, without the permission it needs, asks for it first. Pure.

import {
  canStep,
  effectiveChannels,
  setAlarms,
  setNotifications,
  setNotificationWay,
  setNudges,
  stepTiming,
  type AlertSettings,
} from "../../core/alerts.ts";
import { channelAllowed, type AndroidPermission } from "../android-app.ts";
import type {
  RhythmSwitch,
  SettingsScreenProps,
} from "../../../screens/settings/SettingsScreen.js";

export type Channel = "notifications" | "alarms";

/** The switches on screen: a channel shows off while Nudges is off. */
export function rhythmSwitches(
  a: AlertSettings,
  perms?: ReadonlySet<AndroidPermission>,
) {
  const on = effectiveChannels(a);
  const missing = (channel: Channel) =>
    perms !== undefined && on[channel] && !channelAllowed(perms, channel);
  return {
    nudges: a.nudgesOn,
    notifications: on.notifications,
    bar: a.notifications.bar,
    pinned: a.notifications.pinned,
    popup: a.notifications.popup,
    notificationVibrate: a.notifications.vibrate,
    alarms: on.alarms,
    alarmVibrate: a.alarms.vibrate,
    louder: a.alarms.louder,
    notificationsNeedPermission: missing("notifications"),
    alarmsNeedPermission: missing("alarms"),
    nudgeAfter: hours(a.nudgeAfterMinutes),
    softReminder: hours(a.softReminderMinutes),
    nudgeAfterAt: ends(a, "nudgeAfter"),
    softReminderAt: ends(a, "softReminder"),
    snoozeFor: `${a.snoozeMinutes} min`,
  } satisfies Partial<SettingsScreenProps>;
}

const hours = (minutes: number) =>
  minutes % 60 === 0
    ? `${minutes / 60} h`
    : `${Math.floor(minutes / 60)} h ${minutes % 60} min`;

const ends = (a: AlertSettings, which: "nudgeAfter" | "softReminder") => ({
  least: !canStep(a, which, -1),
  most: !canStep(a, which, 1),
});

/** The settings after tapping `which`, as the screen shows it now. */
export function toggled(a: AlertSettings, which: RhythmSwitch): AlertSettings {
  const shown = rhythmSwitches(a);
  switch (which) {
    case "nudges":
      return setNudges(a, !a.nudgesOn);
    case "notifications":
      return setNotifications(a, !shown.notifications);
    case "bar":
    case "popup":
      return setNotificationWay(a, which, !a.notifications[which]);
    case "pinned":
      return {
        ...a,
        notifications: { ...a.notifications, pinned: !a.notifications.pinned },
      };
    case "notificationVibrate":
      return {
        ...a,
        notifications: { ...a.notifications, vibrate: !a.notifications.vibrate },
      };
    case "alarms":
      return setAlarms(a, !shown.alarms);
    case "alarmVibrate":
      return { ...a, alarms: { ...a.alarms, vibrate: !a.alarms.vibrate } };
    case "louder":
      return { ...a, alarms: { ...a.alarms, louder: !a.alarms.louder } };
  }
}

/**
 * The channel to ask Android for before this tap can take effect, or null: only inside the
 * Android app (when `perms` is known), only when the tap turns that channel on.
 */
export function permissionToAsk(
  a: AlertSettings,
  which: RhythmSwitch,
  perms: ReadonlySet<AndroidPermission> | undefined,
): Channel | null {
  if (perms === undefined) return null;
  const before = effectiveChannels(a);
  const after = effectiveChannels(toggled(a, which));
  for (const channel of ["notifications", "alarms"] as const) {
    if (!before[channel] && after[channel] && !channelAllowed(perms, channel)) {
      return channel;
    }
  }
  return null;
}

export function stepped(
  a: AlertSettings,
  which: "nudgeAfter" | "softReminder",
  delta: -1 | 1,
): AlertSettings {
  return stepTiming(a, which, delta);
}

/** A tap waiting on Android's answer, kept across the app reopening Settings. */
export interface PendingAsk {
  which: RhythmSwitch;
  channel: Channel;
  /** UTC ms it was asked. */
  at: number;
}

/** An ask older than this is forgotten: the person went elsewhere. */
export const PENDING_ASK_MS = 10 * 60 * 1000;

/**
 * When Settings opens again after an ask: the tap to apply now that Android said yes, or null
 * (it said no, the ask is too old, or nothing was asked).
 */
export function resolvePendingAsk(
  pending: PendingAsk | null,
  perms: ReadonlySet<AndroidPermission> | undefined,
  now: number,
): RhythmSwitch | null {
  if (!pending || perms === undefined) return null;
  if (now - pending.at > PENDING_ASK_MS) return null;
  return channelAllowed(perms, pending.channel) ? pending.which : null;
}

export function parsePendingAsk(raw: string | null): PendingAsk | null {
  if (!raw) return null;
  try {
    const value = JSON.parse(raw) as Partial<PendingAsk>;
    if (
      typeof value.which === "string" &&
      (value.channel === "notifications" || value.channel === "alarms") &&
      typeof value.at === "number"
    ) {
      return value as PendingAsk;
    }
  } catch {
    // Not ours, or damaged: nothing pending.
  }
  return null;
}
