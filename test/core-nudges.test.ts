// Seam: unit, the pure nudge rules (src/core/nudges.ts, ADR 0022): which nudge is due at a given
// moment, what it says, which buttons it has, when the next one comes, and the list the Android app
// rings on the phone. The cases follow a day on the nudges canvas.
import { describe, expect, it } from "vitest";

import { HOUR_MS, MINUTE_MS, zonedTimeToUtc } from "../src/core/local-time.ts";
import { daySchedule, planNudges, type NudgeInput } from "../src/core/nudges.ts";
import { DEFAULT_ROUTINES, type WakeAlarm } from "../src/core/routines.ts";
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
    });
  });

  it("stays quiet after the morning nudge until something is logged", () => {
    expect(plan({ now: at(14) }).nextAt).toBeNull();
  });
});

describe("planNudges: a day that starts late (ADR 0053)", () => {
  const waking = (wake: Partial<WakeAlarm>) => ({
    routines: {
      ...DEFAULT_ROUTINES,
      wake: { ...DEFAULT_ROUTINES.wake, on: true, ...wake },
    },
  });
  const TEN = 10 * 60;

  it("waits until 30 minutes after waking up", () => {
    expect(plan(waking({ minutes: TEN })).nextAt).toBe(at(10, 30));
    expect(plan({ ...waking({ minutes: TEN }), now: at(9, 31) }).current).toBeNull();
  });

  it("stays at 9:30 when that is later, or with no wake alarm that day", () => {
    expect(plan(waking({ minutes: 7 * 60 + 45 })).nextAt).toBe(at(9, 30));
    expect(plan(waking({ minutes: TEN, on: false })).nextAt).toBe(at(9, 30));
    expect(plan(waking({ minutes: TEN, offDays: [day] })).nextAt).toBe(at(9, 30));
  });

  it("follows that day's own wake time", () => {
    const moved = waking({ dayTimes: { [day]: 11 * 60 } });
    expect(plan(moved).nextAt).toBe(at(11, 30));
    // 2026-12-15 is a Tuesday.
    const tuesday = waking({ byDay: [null, TEN, null, null, null, null, null] });
    expect(plan(tuesday).nextAt).toBe(at(10, 30));
  });

  it("names the meal it is by then", () => {
    const { current } = plan({ ...waking({ minutes: 12 * 60 }), now: at(12, 30) });
    expect(current).toMatchObject({
      title: "Time for lunch",
      body: "Eat something to start your day on track.",
    });
  });

  it("moves tomorrow's morning nudge by tomorrow's wake time", () => {
    const { tomorrowMorning } = daySchedule(
      {
        day,
        entries: [entry("d", 18, 50)],
        closed: null,
        tz,
        cutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES,
        now: at(19),
        ...waking({ dayTimes: { "2026-12-16": TEN } }),
      },
      "2026-12-16",
    );
    expect(tomorrowMorning.at).toBe(
      zonedTimeToUtc({ year: 2026, month: 12, day: 16, hour: 10, minute: 30 }, tz),
    );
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

describe("daySchedule: the list the Android app rings", () => {
  it("lists every nudge still to come today, then tomorrow's 9:30", () => {
    const { nudges, tomorrowMorning } = daySchedule(
      {
        day,
        entries: [entry("d", 18, 50)],
        closed: null,
        tz,
        cutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES,
        now: at(19),
      },
      "2026-12-16",
    );
    expect(nudges.map((n) => [n.id, n.at, n.actions])).toEqual([
      [`${day}:window:d`, at(21, 50), ["log", "bed"]],
      [`${day}:follow-up:d`, at(22, 50), ["log", "bed"]],
      [`${day}:long-gap:d:5`, at(23, 50), ["log", "bed"]],
    ]);
    expect(nudges[0]!.title).toBe("Time for an evening snack?");
    expect(nudges[0]!.since).toEqual({ at: at(18, 50), name: "Dinner" });
    expect(tomorrowMorning.since).toBeNull();
    expect(tomorrowMorning).toMatchObject({
      id: "2026-12-16:morning",
      at: zonedTimeToUtc({ year: 2026, month: 12, day: 16, hour: 9, minute: 30 }, tz),
      title: "Time for breakfast",
    });
  });

  it("leaves out what has passed, and the whole day once it is closed", () => {
    const input = {
      day,
      entries: [entry("b", 9, 30)],
      closed: null,
      tz,
      cutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES,
      now: at(13, 45),
    };
    expect(daySchedule(input, "2026-12-16").nudges[0]!.id).toBe(`${day}:long-gap:b:5`);
    expect(daySchedule(input, "2026-12-16").nudges[0]!.since).toEqual({
      at: at(9, 30),
      name: "Breakfast",
    });
    const closed = { userId: "u", day, closedAt: at(13, 50), closedBy: "bed" as const };
    expect(daySchedule({ ...input, closed }, "2026-12-16").nudges).toEqual([]);
  });
});

describe("Settings › Nudges timings (ADR 0027)", () => {
  const breakfast = [entry("b", 9, 30)];
  const timing = (after: number, soft: number, stopAt = 0) => ({
    nudgeAfterMs: after * HOUR_MS,
    softReminderMs: soft * HOUR_MS,
    stopAtMinutes: stopAt,
  });

  it("nudges after the chosen gap and says so", () => {
    const { current, nextAt } = plan({
      entries: breakfast,
      now: at(11, 31),
      timing: timing(2, 3),
    });
    expect(current).toMatchObject({ kind: "window", dueAt: at(11, 30) });
    expect(current!.body).toContain("about 2 hours since breakfast");
    expect(nextAt).toBe(at(12, 30));
  });

  it("starts the long-gap nudges an hour after the soft reminder", () => {
    const { nudges } = daySchedule(
      {
        day,
        entries: breakfast,
        closed: null,
        tz,
        cutoffMinutes: 300,
        now: at(9, 31),
        timing: timing(2, 3),
      },
      "2026-12-16",
    );
    expect(nudges.map((n) => n.at).slice(0, 3)).toEqual([
      at(11, 30),
      at(12, 30),
      at(13, 30),
    ]);
    expect(nudges[2]!.id).toBe("2026-12-15:long-gap:b:4");
  });

  it("stops at the chosen time, that night when it is before the day cutoff", () => {
    const evening = [entry("d", 18)];
    const base = {
      day,
      entries: evening,
      closed: null,
      tz,
      cutoffMinutes: 300,
      now: at(18, 1),
    };
    const at10pm = daySchedule(
      { ...base, timing: timing(3, 4, 22 * 60) },
      "2026-12-16",
    );
    expect(at10pm.nudges.map((n) => n.at)).toEqual([at(21)]);
    // 1 am is the next calendar day, past the midnight auto-close: midnight still ends the day.
    const at1am = daySchedule({ ...base, timing: timing(3, 4, 60) }, "2026-12-16");
    const midnight = daySchedule(base, "2026-12-16");
    expect(at1am.nudges).toEqual(midnight.nudges);
  });
});
