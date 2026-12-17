// Seam: the web side of nudges (ADR 0022, 0025). Unit: the nudge list the server hands the
// Android app, built from a day answer (pure, fixed times), Today's "next nudge at", and the
// Going to bed link. The rules themselves are tested in core-nudges.test.ts.
import { describe, expect, it } from "vitest";

import { HOUR_MS } from "../src/core/local-time.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../src/core/types.ts";
import type { DayView } from "../src/app/api.ts";
import { bedDayFrom } from "../src/app/view/bed-link.ts";
import {
  hasWaitingNudgeKey,
  NUDGE_KEY_KEY,
  NUDGE_KEY_STATUS,
  registerNudgeKey,
  takeNudgeKey,
} from "../src/app/nudge-key.ts";
import { nextNudgeAt } from "../src/app/view/nudges.ts";
import { nudgeMessage as coreNudgeMessage } from "../src/core/nudges.ts";

const TZ = "America/Toronto";
const CUTOFF = DEFAULT_DAY_CUTOFF_MINUTES;
const DAY = "2026-12-14";
/** A Toronto local time in December (UTC-5). */
const at = (local: string) => Date.parse(`${local}-05:00`);

/** The list for a day answer, as `GET /api/nudges` builds it. */
function nudgeMessage(view: DayView, tz: string, cutoffMinutes: number, now: number) {
  return coreNudgeMessage({
    day: view.day,
    entries: view.entries,
    closed: view.closed ? { userId: "", day: view.day, ...view.closed } : null,
    tz,
    cutoffMinutes,
    now,
  });
}

function dayView(times: string[], closedAt?: string): DayView {
  return {
    day: DAY,
    closed: closedAt ? { closedAt: at(closedAt), closedBy: "bed" } : null,
    entries: times.map((time, i) => ({
      id: `e${i}`,
      startedAt: at(time),
      tz: TZ,
      day: DAY,
      note: null,
      createdAt: at(time),
      name: i === 0 ? "Breakfast" : "Lunch",
      gapMs: null,
      duringTheNight: false,
      photos: [],
    })),
  };
}

describe("the nudge list for the Android app", () => {
  it("lists the rest of the day after the last log, and tomorrow's morning nudge", () => {
    const message = nudgeMessage(
      dayView(["2026-12-14T09:40"]),
      TZ,
      CUTOFF,
      at("2026-12-14T10:00"),
    );
    expect(message.type).toBe("ankr.nudges");
    expect(message.version).toBe(1);
    expect(message.nudges[0]).toMatchObject({
      id: `${DAY}:window:e0`,
      at: at("2026-12-14T12:40"),
      title: "Time for lunch",
      actions: ["log", "snooze"],
    });
    expect(message.nudges[1]!.at).toBe(at("2026-12-14T13:40"));
    expect(message.tomorrowMorning).toMatchObject({
      id: "2026-12-15:morning",
      at: at("2026-12-15T09:30"),
    });
  });

  it("drops nudges already past, so a resent list never rings them again", () => {
    const message = nudgeMessage(
      dayView(["2026-12-14T09:40"]),
      TZ,
      CUTOFF,
      at("2026-12-14T13:00"),
    );
    expect(message.nudges[0]!.at).toBe(at("2026-12-14T13:40"));
  });

  it("is empty once the day is closed, keeping only tomorrow's morning nudge", () => {
    const message = nudgeMessage(
      dayView(["2026-12-14T09:40"], "2026-12-14T22:00"),
      TZ,
      CUTOFF,
      at("2026-12-14T22:05"),
    );
    expect(message.nudges).toEqual([]);
    expect(message.tomorrowMorning.at).toBe(at("2026-12-15T09:30"));
  });

  it("gives Today the same next nudge the Android app will ring", () => {
    const view = dayView(["2026-12-14T09:40"]);
    const now = at("2026-12-14T10:00");
    expect(nextNudgeAt(view, TZ, CUTOFF, now)).toBe(
      nudgeMessage(view, TZ, CUTOFF, now).nudges[0]!.at,
    );
    expect(nextNudgeAt(view, TZ, CUTOFF, now)).toBe(
      at("2026-12-14T09:40") + 3 * HOUR_MS,
    );
  });
});

describe("the Going to bed link", () => {
  it("reads the day from /?bed=<day>", () => {
    expect(bedDayFrom("?bed=2026-12-14")).toBe("2026-12-14");
  });

  it("ignores no day, a malformed day or an impossible date", () => {
    expect(bedDayFrom("")).toBeNull();
    expect(bedDayFrom("?bed=tonight")).toBeNull();
    expect(bedDayFrom("?bed=2026-02-30")).toBeNull();
  });
});

describe("the Android app's nudge key", () => {
  const KEY = "k".repeat(43);
  const APP = "android-app://build.didi.ankr/";
  const memory = () => {
    const items = new Map<string, string>();
    return {
      items,
      getItem: (k: string) => items.get(k) ?? null,
      setItem: (k: string, v: string) => void items.set(k, v),
      removeItem: (k: string) => void items.delete(k),
    };
  };

  it("keeps a key the app brought, and drops it from the address", () => {
    const storage = memory();
    const tidy = takeNudgeKey(
      `https://ankr.didi.build/add#nudgeKey=${KEY}`,
      APP,
      storage,
    );
    expect(tidy).toBe("/add");
    expect(storage.getItem(NUDGE_KEY_KEY)).toBe(KEY);
  });

  it("holds a key from outside the app until Connect nudges is tapped", async () => {
    const storage = memory();
    const tidy = takeNudgeKey(
      `https://ankr.didi.build/#nudgeKey=${KEY}`,
      "https://example.com/",
      storage,
    );
    expect(tidy).toBe("/");
    expect(hasWaitingNudgeKey(storage)).toBe(true);
    const sent: string[] = [];
    const api = { registerNudgeKey: async (k: string) => void sent.push(k) };
    expect(await registerNudgeKey(api, storage)).toBe(false);
    expect(sent).toEqual([]);
    expect(await registerNudgeKey(api, storage, true)).toBe(true);
    expect(sent).toEqual([KEY]);
    expect(hasWaitingNudgeKey(storage)).toBe(false);
  });

  it("leaves an address without a key alone", () => {
    expect(
      takeNudgeKey("https://ankr.didi.build/?bed=x", APP, memory()),
    ).toBeUndefined();
  });

  it("registers a key the app brought by itself, once, and keeps it after a failure", async () => {
    const storage = memory();
    takeNudgeKey(`https://ankr.didi.build/#nudgeKey=${KEY}`, APP, storage);
    const sent: string[] = [];
    await registerNudgeKey(
      { registerNudgeKey: async () => Promise.reject(new Error("offline")) },
      storage,
    );
    expect(storage.getItem(NUDGE_KEY_KEY)).toBe(KEY);
    await registerNudgeKey(
      { registerNudgeKey: async (k) => void sent.push(k) },
      storage,
    );
    await registerNudgeKey(
      { registerNudgeKey: async (k) => void sent.push(k) },
      storage,
    );
    expect(sent).toEqual([KEY]);
    expect(storage.getItem(NUDGE_KEY_STATUS)).toBe("connected");
  });
});
