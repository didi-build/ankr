// Seam: unit, the switch rules of Settings › My rhythm (src/core/alerts.ts, ADR 0027), as Didi
// locked them on the Settings canvas (board C3_Rhythm). The page and the server both use them.
import { describe, expect, it } from "vitest";

import {
  alertsFrom,
  canStep,
  DEFAULT_ALERTS,
  effectiveChannels,
  setAlarms,
  setNotifications,
  setNotificationWay,
  setNudges,
  stepTiming,
  validTiming,
} from "../src/core/alerts.ts";

describe("the Nudges switch", () => {
  it("turns both channels off, and back on as they were", () => {
    const noAlarms = setAlarms(DEFAULT_ALERTS, false);
    const off = setNudges(noAlarms, false);
    expect(effectiveChannels(off)).toEqual({ notifications: false, alarms: false });
    expect(effectiveChannels(setNudges(off, true))).toEqual({
      notifications: true,
      alarms: false,
    });
  });

  it("is turned on by turning a channel on", () => {
    const off = setNudges(setAlarms(DEFAULT_ALERTS, false), false);
    expect(setAlarms(off, true).nudgesOn).toBe(true);
    expect(setNotifications(off, true).nudgesOn).toBe(true);
    expect(setNotificationWay(off, "popup", true).nudgesOn).toBe(true);
  });
});

describe("Notifications", () => {
  it("on turns the bar and the pop-up on; off turns both off", () => {
    const off = setNotifications(DEFAULT_ALERTS, false);
    expect(off.notifications).toMatchObject({ bar: false, popup: false });
    expect(effectiveChannels(off).notifications).toBe(false);
    expect(setNotifications(off, true).notifications).toMatchObject({
      bar: true,
      popup: true,
    });
  });

  it("stays on with either way on, and turns off with both off", () => {
    const barOnly = setNotificationWay(DEFAULT_ALERTS, "popup", false);
    expect(effectiveChannels(barOnly).notifications).toBe(true);
    expect(
      effectiveChannels(setNotificationWay(barOnly, "bar", false)).notifications,
    ).toBe(false);
  });
});

describe("the timing steppers", () => {
  it("move by an hour and keep the soft reminder after the nudge", () => {
    const later = stepTiming(DEFAULT_ALERTS, "nudgeAfter", 1);
    expect([later.nudgeAfterMinutes, later.softReminderMinutes]).toEqual([240, 300]);
    expect(canStep(DEFAULT_ALERTS, "softReminder", -1)).toBe(false);
    expect(canStep(DEFAULT_ALERTS, "nudgeAfter", -1)).toBe(true);
    const earliest = stepTiming(DEFAULT_ALERTS, "nudgeAfter", -1);
    expect(canStep(earliest, "nudgeAfter", -1)).toBe(false);
    const latest = stepTiming(
      stepTiming(DEFAULT_ALERTS, "softReminder", 1),
      "softReminder",
      1,
    );
    expect(latest.softReminderMinutes).toBe(360);
    expect(canStep(latest, "softReminder", 1)).toBe(false);
    expect(validTiming(latest)).toBe(true);
  });
});

describe("alertsFrom", () => {
  it("fills anything missing or mistyped with the defaults", () => {
    expect(alertsFrom(null)).toEqual(DEFAULT_ALERTS);
    expect(alertsFrom({ nudgesOn: false, alarms: { on: "yes" } })).toEqual({
      ...DEFAULT_ALERTS,
      nudgesOn: false,
    });
  });
});
