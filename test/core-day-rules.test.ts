// Seam: src/core/day-rules.ts (unit: pure functions with a fixed Clock; ADR 0011 rules 1 to 4).
// Proves which day a log counts for around midnight, the 5 AM cutoff edge, a changed cutoff,
// time-zone changes and daylight saving, plus Going to bed, the midnight auto-close and night logs.
import { describe, expect, it } from "vitest";

import {
  autoCloseAt,
  autoCloseIfDue,
  canGoToBed,
  dayFor,
  goToBed,
  isDuringTheNight,
  minutesIntoDay,
} from "../src/core/day-rules.ts";
import type { Clock } from "../src/core/ports.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES, type ClosedDay } from "../src/core/types.ts";

const TORONTO = "America/Toronto";
const LOS_ANGELES = "America/Los_Angeles";
const CUTOFF = DEFAULT_DAY_CUTOFF_MINUTES;
/** Toronto in December is UTC-5. */
const toronto = (local: string) => Date.parse(`${local}-05:00`);
const clockAt = (utcMs: number): Clock => ({ now: () => utcMs });

describe("dayFor", () => {
  it("puts a daytime log on its calendar date", () => {
    expect(dayFor(toronto("2026-12-14T09:30"), TORONTO, CUTOFF)).toBe("2026-12-14");
  });

  it("keeps logs on both sides of midnight on the same day", () => {
    expect(dayFor(toronto("2026-12-14T23:59"), TORONTO, CUTOFF)).toBe("2026-12-14");
    expect(dayFor(toronto("2026-12-15T00:01"), TORONTO, CUTOFF)).toBe("2026-12-14");
  });

  it("switches day exactly at the 5 AM cutoff", () => {
    expect(dayFor(toronto("2026-12-15T04:59"), TORONTO, CUTOFF)).toBe("2026-12-14");
    expect(dayFor(toronto("2026-12-15T05:00"), TORONTO, CUTOFF)).toBe("2026-12-15");
  });

  it("uses an adjusted cutoff", () => {
    expect(dayFor(toronto("2026-12-15T05:30"), TORONTO, 6 * 60)).toBe("2026-12-14");
    // A cutoff of 0 is plain midnight.
    expect(dayFor(toronto("2026-12-15T00:01"), TORONTO, 0)).toBe("2026-12-15");
  });

  it("reads each log in the zone it was logged in", () => {
    // The same instant: 5:30 AM in Toronto, 2:30 AM in Los Angeles.
    const instant = toronto("2026-12-15T05:30");
    expect(dayFor(instant, TORONTO, CUTOFF)).toBe("2026-12-15");
    expect(dayFor(instant, LOS_ANGELES, CUTOFF)).toBe("2026-12-14");
  });

  it("holds the cutoff on the night clocks go back", () => {
    // 2026-11-01: 4:59 AM EST is 09:59Z, 5:00 AM EST is 10:00Z.
    expect(dayFor(Date.parse("2026-11-01T09:59:00Z"), TORONTO, CUTOFF)).toBe(
      "2026-10-31",
    );
    expect(dayFor(Date.parse("2026-11-01T10:00:00Z"), TORONTO, CUTOFF)).toBe(
      "2026-11-01",
    );
  });
});

describe("minutesIntoDay", () => {
  it("runs past midnight until the cutoff", () => {
    expect(minutesIntoDay(toronto("2026-12-14T09:00"), TORONTO, CUTOFF)).toBe(540);
    expect(minutesIntoDay(toronto("2026-12-15T01:00"), TORONTO, CUTOFF)).toBe(25 * 60);
    expect(minutesIntoDay(toronto("2026-12-15T05:00"), TORONTO, CUTOFF)).toBe(300);
  });
});

describe("autoCloseAt", () => {
  it("is the midnight that ends the day, in the day's zone", () => {
    expect(autoCloseAt("2026-12-14", TORONTO)).toBe(toronto("2026-12-15T00:00"));
    expect(autoCloseAt("2026-12-14", LOS_ANGELES)).toBe(
      Date.parse("2026-12-15T08:00:00Z"),
    );
  });

  it("follows a daylight-saving change during the day", () => {
    // The day 2026-11-01 starts in EDT and ends in EST.
    expect(autoCloseAt("2026-11-01", TORONTO)).toBe(Date.parse("2026-11-02T05:00:00Z"));
  });
});

describe("Going to bed", () => {
  const day = "2026-12-14";

  it("is offered from 9 PM until midnight", () => {
    const offered = (local: string) =>
      canGoToBed(day, null, TORONTO, CUTOFF, clockAt(toronto(local)));
    expect(offered("2026-12-14T20:59")).toBe(false);
    expect(offered("2026-12-14T21:00")).toBe(true);
    expect(offered("2026-12-14T23:59")).toBe(true);
    // From midnight the day has auto-closed.
    expect(offered("2026-12-15T00:00")).toBe(false);
  });

  it("is not offered once the day is closed, or for another day", () => {
    const now = clockAt(toronto("2026-12-14T22:00"));
    const closed: ClosedDay = { userId: "u1", day, closedAt: 0, closedBy: "bed" };
    expect(canGoToBed(day, closed, TORONTO, CUTOFF, now)).toBe(false);
    expect(canGoToBed("2026-12-13", null, TORONTO, CUTOFF, now)).toBe(false);
  });

  it("closes the day now, by bed", () => {
    const now = toronto("2026-12-14T22:15");
    expect(goToBed("u1", day, clockAt(now))).toEqual({
      userId: "u1",
      day,
      closedAt: now,
      closedBy: "bed",
    });
  });
});

describe("autoCloseIfDue", () => {
  const day = "2026-12-14";

  it("does nothing before midnight", () => {
    const now = clockAt(toronto("2026-12-14T23:59"));
    expect(autoCloseIfDue("u1", day, null, TORONTO, now)).toBeNull();
  });

  it("closes at midnight, dated midnight, when checked later", () => {
    const now = clockAt(toronto("2026-12-15T07:40"));
    expect(autoCloseIfDue("u1", day, null, TORONTO, now)).toEqual({
      userId: "u1",
      day,
      closedAt: toronto("2026-12-15T00:00"),
      closedBy: "auto",
    });
  });

  it("leaves a day closed by bed alone", () => {
    const closed: ClosedDay = {
      userId: "u1",
      day,
      closedAt: toronto("2026-12-14T22:15"),
      closedBy: "bed",
    };
    const now = clockAt(toronto("2026-12-15T07:40"));
    expect(autoCloseIfDue("u1", day, closed, TORONTO, now)).toBeNull();
  });
});

describe("night logs", () => {
  const bed: ClosedDay = {
    userId: "u1",
    day: "2026-12-14",
    closedAt: toronto("2026-12-14T22:15"),
    closedBy: "bed",
  };

  it("counts a log after bed and before the cutoff for the closed day, during the night", () => {
    const snack = toronto("2026-12-15T02:10");
    expect(dayFor(snack, TORONTO, CUTOFF)).toBe(bed.day);
    expect(isDuringTheNight(snack, bed)).toBe(true);
  });

  it("does not flag logs before bed, or any log of an open day", () => {
    expect(isDuringTheNight(toronto("2026-12-14T19:00"), bed)).toBe(false);
    expect(isDuringTheNight(toronto("2026-12-15T02:10"), null)).toBe(false);
  });

  it("flags a log after the midnight auto-close too", () => {
    const auto: ClosedDay = {
      ...bed,
      closedAt: autoCloseAt(bed.day, TORONTO),
      closedBy: "auto",
    };
    expect(isDuringTheNight(toronto("2026-12-15T00:30"), auto)).toBe(true);
  });

  it("starts a new day at the cutoff instead of reopening the old one", () => {
    expect(dayFor(toronto("2026-12-15T05:00"), TORONTO, CUTOFF)).toBe("2026-12-15");
  });
});
