// Seam: src/core/entry-rules.ts (unit: pure functions with a fixed Clock; ADR 0011 rules 5 to 9).
// Proves entry names at every naming-window edge, names read in each entry's own time zone, gaps,
// the next window and its countdown, joining the last entry at 44, 45 and 46 minutes, and the day
// timeline with night logs.
import { describe, expect, it } from "vitest";

import { autoCloseAt } from "../src/core/day-rules.ts";
import {
  countdown,
  describeDay,
  gapsBetween,
  nameEntries,
  nextWindowAfter,
  nextWindowForDay,
  offersJoinLastEntry,
} from "../src/core/entry-rules.ts";
import { HOUR_MS, MINUTE_MS } from "../src/core/local-time.ts";
import type { Clock } from "../src/core/ports.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES, type ClosedDay } from "../src/core/types.ts";

const TORONTO = "America/Toronto";
const LOS_ANGELES = "America/Los_Angeles";
const CUTOFF = DEFAULT_DAY_CUTOFF_MINUTES;
const toronto = (local: string) => Date.parse(`${local}-05:00`);
const clockAt = (utcMs: number): Clock => ({ now: () => utcMs });

/** Entries at these Toronto times on 2026-12-14 (a time before 05:00 is the next morning). */
const day = (...times: string[]) =>
  times.map((time, i) => ({
    id: `e${i}`,
    tz: TORONTO,
    startedAt: toronto(`2026-12-${time < "05:00" ? "15" : "14"}T${time}`),
  }));

const names = (...times: string[]) => nameEntries(day(...times), CUTOFF);

describe("nameEntries", () => {
  it("names a usual day", () => {
    expect(names("09:30", "12:40", "15:30", "18:45", "22:00")).toEqual([
      "Breakfast",
      "Lunch",
      "Afternoon snack",
      "Dinner",
      "Evening snack",
    ]);
  });

  it("calls the first log Breakfast only before 11:30", () => {
    expect(names("11:29")).toEqual(["Breakfast"]);
    expect(names("11:30")).toEqual(["Lunch"]);
  });

  it("calls a later log before noon a Morning snack", () => {
    expect(names("08:00", "10:30", "11:45")).toEqual([
      "Breakfast",
      "Morning snack",
      "Lunch",
    ]);
  });

  it("holds the lunch window edges at 11:30 and 2:30", () => {
    expect(names("09:00", "14:29")).toEqual(["Breakfast", "Lunch"]);
    expect(names("09:00", "14:30")).toEqual(["Breakfast", "Afternoon snack"]);
  });

  it("holds the dinner window edges at 5:30 and 9:30", () => {
    expect(names("09:00", "17:29")).toEqual(["Breakfast", "Afternoon snack"]);
    expect(names("09:00", "17:30")).toEqual(["Breakfast", "Dinner"]);
    expect(names("09:00", "21:29")).toEqual(["Breakfast", "Dinner"]);
    expect(names("09:00", "21:30")).toEqual(["Breakfast", "Evening snack"]);
  });

  it("makes a second log in a meal window a snack", () => {
    expect(names("09:00", "12:00", "14:00", "18:00", "20:30")).toEqual([
      "Breakfast",
      "Lunch",
      "Afternoon snack",
      "Dinner",
      "Evening snack",
    ]);
  });

  it("calls a log after midnight a Late snack", () => {
    expect(names("09:00", "00:30", "04:59")).toEqual([
      "Breakfast",
      "Late snack",
      "Late snack",
    ]);
  });

  it("reads each entry's time in the zone it was logged in", () => {
    // 11:45 in Toronto is 8:45 in Los Angeles: logged there, it is Breakfast.
    const instant = toronto("2026-12-14T11:45");
    expect(nameEntries([{ startedAt: instant, tz: LOS_ANGELES }], CUTOFF)).toEqual([
      "Breakfast",
    ]);
    expect(nameEntries([{ startedAt: instant, tz: TORONTO }], CUTOFF)).toEqual([
      "Lunch",
    ]);
  });
});

describe("gapsBetween", () => {
  it("is the time since the previous entry's first photo, none for the first", () => {
    expect(gapsBetween(day("09:30", "12:40", "15:30"))).toEqual([
      null,
      3 * HOUR_MS + 10 * MINUTE_MS,
      2 * HOUR_MS + 50 * MINUTE_MS,
    ]);
  });
});

describe("next window", () => {
  const last = toronto("2026-12-14T12:40");

  it("opens 3 hours and closes 4 hours after the last entry's first photo", () => {
    expect(nextWindowAfter(last)).toEqual({
      opensAt: toronto("2026-12-14T15:40"),
      closesAt: toronto("2026-12-14T16:40"),
    });
  });

  it("follows the latest entry, whatever order entries arrive in", () => {
    const entries = day("12:40", "09:30");
    expect(nextWindowForDay(entries, null)).toEqual(nextWindowAfter(last));
  });

  it("has no window before the first log or once the day is closed", () => {
    const closed: ClosedDay = {
      userId: "u1",
      day: "2026-12-14",
      closedAt: 0,
      closedBy: "bed",
    };
    expect(nextWindowForDay([], null)).toBeNull();
    expect(nextWindowForDay(day("09:30"), closed)).toBeNull();
  });

  it("counts down to the window, through it, and past it", () => {
    const window = nextWindowAfter(last);
    const at = (local: string) =>
      countdown(window, clockAt(toronto(`2026-12-14T${local}`)));
    expect(at("14:40")).toEqual({ phase: "before", msUntilOpen: HOUR_MS });
    expect(at("15:40")).toEqual({ phase: "open", msUntilClose: HOUR_MS });
    expect(at("16:39")).toEqual({ phase: "open", msUntilClose: MINUTE_MS });
    expect(at("16:40")).toEqual({ phase: "after", msSinceClose: 0 });
  });
});

describe("offersJoinLastEntry", () => {
  const last = { startedAt: toronto("2026-12-14T12:10"), day: "2026-12-14" };
  const offered = (minutesAfter: number) =>
    offersJoinLastEntry(
      last,
      last.startedAt + minutesAfter * MINUTE_MS,
      TORONTO,
      CUTOFF,
    );

  it("offers a photo up to 45 minutes after the last entry's first photo", () => {
    expect(offered(0)).toBe(true);
    expect(offered(44)).toBe(true);
    expect(offered(45)).toBe(true);
    expect(offered(46)).toBe(false);
  });

  it("does not offer a photo taken before the last entry", () => {
    expect(offered(-1)).toBe(false);
  });

  it("does not offer a photo that counts for the next day", () => {
    const lateLast = { startedAt: toronto("2026-12-15T04:40"), day: "2026-12-14" };
    const at5 = toronto("2026-12-15T05:00");
    expect(offersJoinLastEntry(lateLast, at5, TORONTO, CUTOFF)).toBe(false);
  });
});

describe("describeDay", () => {
  it("orders entries and adds names, gaps and night logs", () => {
    const entries = day("22:30", "09:30", "02:10", "12:40");
    const bed: ClosedDay = {
      userId: "u1",
      day: "2026-12-14",
      closedAt: toronto("2026-12-14T23:00"),
      closedBy: "bed",
    };
    const items = describeDay(entries, bed, CUTOFF);
    expect(
      items.map(({ entry, name, gapMs, duringTheNight }) => [
        entry.id,
        name,
        gapMs === null ? null : gapMs / MINUTE_MS,
        duringTheNight,
      ]),
    ).toEqual([
      ["e1", "Breakfast", null, false],
      ["e3", "Lunch", 190, false],
      ["e0", "Evening snack", 590, false],
      ["e2", "Late snack", 220, true],
    ]);
  });

  it("marks logs after a midnight auto-close as during the night", () => {
    const auto: ClosedDay = {
      userId: "u1",
      day: "2026-12-14",
      closedAt: autoCloseAt("2026-12-14", TORONTO),
      closedBy: "auto",
    };
    const items = describeDay(day("09:30", "00:20"), auto, CUTOFF);
    expect(items.map((item) => item.duringTheNight)).toEqual([false, true]);
  });
});
