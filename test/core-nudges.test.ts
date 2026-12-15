// Seam: unit, the pure nudge rules (src/core/nudges.ts, ADR 0021): which nudge is due at a given
// moment, what it says, which buttons it has, and when the next one comes. The Worker's cron job and
// Today both call these, so the cases follow a day on the nudges canvas.
import { describe, expect, it } from "vitest";

import { HOUR_MS, MINUTE_MS, zonedTimeToUtc } from "../src/core/local-time.ts";
import {
  planNudges,
  snoozeNudge,
  SNOOZE_MS,
  type NudgeInput,
} from "../src/core/nudges.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../src/core/types.ts";

const tz = "America/Toronto";
const day = "2026-12-15";
const at = (hour: number, minute = 0) =>
  zonedTimeToUtc({ year: 2026, month: 12, day: 15, hour, minute }, tz);
const entry = (id: string, hour: number, minute = 0) => ({
  id,
  startedAt: at(hour, minute),
  tz,
});

const plan = (over: Partial<NudgeInput>) =>
  planNudges({
    day,
    entries: [],
    closed: null,
    tz,
    cutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES,
    snooze: null,
    now: at(8),
    ...over,
  });

describe("planNudges: the morning", () => {
  it("waits for 9:30 when nothing is logged", () => {
    expect(plan({ now: at(8) })).toEqual({ current: null, nextAt: at(9, 30) });
  });

  it("nudges for breakfast at 9:30, with Log food and In 30 min", () => {
    const { current } = plan({ now: at(9, 31) });
    expect(current).toMatchObject({
      kind: "morning",
      title: "Time for breakfast",
      actions: ["log", "snooze"],
      sendId: "morning",
    });
  });

  it("stays quiet after the morning nudge until something is logged", () => {
    expect(plan({ now: at(14) }).nextAt).toBeNull();
  });
});

describe("planNudges: after a log", () => {
  const breakfast = [entry("b", 9, 30)];

  it("counts down to the window, 3 hours after the log", () => {
    expect(plan({ entries: breakfast, now: at(11) })).toEqual({
      current: null,
      nextAt: at(12, 30),
    });
  });

  it("names the coming meal and the last one", () => {
    const { current, nextAt } = plan({ entries: breakfast, now: at(12, 30) });
    expect(current).toMatchObject({
      kind: "window",
      title: "Time for lunch",
      body: "It's been about 3 hours since breakfast. Eat something to stay on track.",
      actions: ["log", "snooze"],
    });
    expect(nextAt).toBe(at(13, 30));
  });

  it("follows up at 4 hours", () => {
    expect(plan({ entries: breakfast, now: at(13, 35) }).current).toMatchObject({
      kind: "follow-up",
      title: "Still time for lunch",
      body: "It's been about 4 hours since breakfast. Even a snack helps you stay on track.",
    });
  });

  it("then sends a firmer long-gap nudge every hour", () => {
    const words = [14, 15, 16, 17].map(
      (hour) => plan({ entries: breakfast, now: at(hour, 31) }).current!.title,
    );
    expect(words).toEqual([
      "Time to eat",
      "Please eat something soon",
      "Let's eat now",
      "Let's eat now",
    ]);
    expect(plan({ entries: breakfast, now: at(16, 31) }).current!.body).toBe(
      "It's been 7 hours. Grab whatever's easiest, then snap it.",
    );
  });

  it("calls a snack a snack", () => {
    const { current } = plan({
      entries: [entry("b", 9, 30), entry("l", 12, 40)],
      now: at(15, 41),
    });
    expect(current!.title).toBe("Time for an afternoon snack");
    expect(current!.body).toContain("since lunch");
  });

  it("starts over from a new log", () => {
    const result = plan({ entries: [...breakfast, entry("l", 13)], now: at(14) });
    expect(result).toEqual({ current: null, nextAt: at(16) });
  });
});

describe("planNudges: snoozing", () => {
  const breakfast = [entry("b", 9, 30)];
  const id = "window:b";

  it("allows one snooze of 30 minutes on the nudge showing", () => {
    const shown = plan({ entries: breakfast, now: at(12, 32) });
    expect(snoozeNudge(shown, id, at(12, 32))).toEqual({
      nudgeId: id,
      until: at(12, 32) + SNOOZE_MS,
    });
    expect(snoozeNudge(shown, "window:other", at(12, 32))).toBeNull();
  });

  it("hides the nudge until the snooze ends, then brings it back without In 30 min", () => {
    const snooze = { nudgeId: id, until: at(13, 2) };
    expect(plan({ entries: breakfast, snooze, now: at(12, 45) })).toEqual({
      current: null,
      nextAt: at(13, 2),
    });
    const back = plan({ entries: breakfast, snooze, now: at(13, 5) }).current!;
    expect(back).toMatchObject({ id, actions: ["log"], sendId: `${id}:again` });
    expect(snoozeNudge({ current: back, nextAt: null }, id, at(13, 5))).toBeNull();
  });

  it("never holds back the follow-up", () => {
    const snooze = { nudgeId: id, until: at(13, 2) };
    const later = plan({ entries: breakfast, snooze, now: at(13, 31) }).current!;
    expect(later).toMatchObject({ kind: "follow-up", actions: ["log", "snooze"] });
  });
});

describe("planNudges: the evening and the end of the day", () => {
  const day3 = [entry("b", 9, 30), entry("l", 12, 40), entry("d", 18, 50)];

  it("offers Going to bed instead of In 30 min after the dinner window", () => {
    const { current } = plan({ entries: day3, now: at(21, 51) });
    expect(current).toMatchObject({
      title: "Time for an evening snack?",
      body: "It's been about 3 hours since dinner. Eat something, or heading to bed?",
      actions: ["log", "bed"],
    });
  });

  it("stops once the day is closed", () => {
    const closed = { userId: "u", day, closedAt: at(22), closedBy: "bed" as const };
    expect(plan({ entries: day3, closed, now: at(22, 5) })).toEqual({
      current: null,
      nextAt: null,
    });
  });

  it("sends nothing at or after midnight, and plans nothing past it", () => {
    const late = [entry("s", 21, 30)];
    expect(plan({ entries: late, now: at(23, 59) }).nextAt).toBeNull();
    const midnight = at(23, 59) + MINUTE_MS;
    expect(plan({ entries: late, now: midnight + HOUR_MS })).toEqual({
      current: null,
      nextAt: null,
    });
  });
});
