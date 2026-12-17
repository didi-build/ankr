// Seam: unit, My rhythm's view (src/app/view/rhythm.ts, ADR 0027): what the switches show, what a
// tap changes, and when a tap must first ask Android for a permission through the app.
import { describe, expect, it } from "vitest";

import { DEFAULT_ALERTS, setAlarms, setNudges } from "../src/core/alerts.ts";
import type { AndroidPermission } from "../src/app/android-app.ts";
import {
  PENDING_ASK_MS,
  parsePendingAsk,
  permissionToAsk,
  resolvePendingAsk,
  rhythmSwitches,
  toggled,
} from "../src/app/view/rhythm.ts";

const perms = (...p: AndroidPermission[]) => new Set<AndroidPermission>(p);
const ALL = perms("notifications", "overlay", "fullscreen", "exact");

describe("rhythmSwitches", () => {
  it("shows both channels off while Nudges is off", () => {
    const shown = rhythmSwitches(setNudges(DEFAULT_ALERTS, false));
    expect([shown.nudges, shown.notifications, shown.alarms]).toEqual([
      false,
      false,
      false,
    ]);
  });

  it("shows Grant permission only inside the app, for a channel that is on without it", () => {
    expect(rhythmSwitches(DEFAULT_ALERTS).notificationsNeedPermission).toBe(false);
    const lost = rhythmSwitches(DEFAULT_ALERTS, perms("notifications", "exact"));
    expect(lost.notificationsNeedPermission).toBe(false);
    expect(lost.alarmsNeedPermission).toBe(true);
    const off = rhythmSwitches(setAlarms(DEFAULT_ALERTS, false), perms());
    expect(off.alarmsNeedPermission).toBe(false);
  });

  it("writes the timings and marks the steppers' ends", () => {
    const shown = rhythmSwitches(DEFAULT_ALERTS);
    expect([shown.nudgeAfter, shown.softReminder, shown.snoozeFor]).toEqual([
      "3 h",
      "4 h",
      "30 min",
    ]);
    expect(shown.softReminderAt).toEqual({ least: true, most: false });
  });
});

describe("toggled", () => {
  it("turns a channel on from Nudges off, which turns Nudges on", () => {
    const off = setNudges(DEFAULT_ALERTS, false);
    const next = toggled(off, "alarms");
    expect(next.nudgesOn).toBe(true);
    expect(rhythmSwitches(next).alarms).toBe(true);
  });

  it("turns Notifications off once the bar and the pop-up are both off", () => {
    const noBar = toggled(DEFAULT_ALERTS, "bar");
    expect(rhythmSwitches(noBar).notifications).toBe(true);
    expect(rhythmSwitches(toggled(noBar, "popup")).notifications).toBe(false);
  });
});

describe("permissionToAsk", () => {
  const noAlarms = setAlarms(DEFAULT_ALERTS, false);

  it("asks nothing outside the app, or when Android already allows it", () => {
    expect(permissionToAsk(noAlarms, "alarms", undefined)).toBeNull();
    expect(permissionToAsk(noAlarms, "alarms", ALL)).toBeNull();
  });

  it("asks for the channel a tap would turn on without its permission", () => {
    expect(permissionToAsk(noAlarms, "alarms", perms("notifications"))).toBe("alarms");
    const allOff = setNudges(DEFAULT_ALERTS, false);
    expect(
      permissionToAsk(allOff, "notifications", perms("overlay", "fullscreen")),
    ).toBe("notifications");
  });

  it("never asks to turn something off", () => {
    expect(permissionToAsk(DEFAULT_ALERTS, "alarms", perms())).toBeNull();
  });
});

describe("a pending ask", () => {
  const pending = { which: "alarms" as const, channel: "alarms" as const, at: 1_000 };

  it("applies the tap when Android said yes, soon enough", () => {
    expect(resolvePendingAsk(pending, ALL, 2_000)).toBe("alarms");
    expect(resolvePendingAsk(pending, perms("overlay"), 2_000)).toBeNull();
    expect(resolvePendingAsk(pending, ALL, 1_000 + PENDING_ASK_MS + 1)).toBeNull();
    expect(resolvePendingAsk(pending, undefined, 2_000)).toBeNull();
  });

  it("reads only what it wrote", () => {
    expect(parsePendingAsk(JSON.stringify(pending))).toEqual(pending);
    expect(parsePendingAsk("{oops")).toBeNull();
    expect(
      parsePendingAsk(JSON.stringify({ which: "alarms", channel: "x", at: 1 })),
    ).toBeNull();
  });
});
