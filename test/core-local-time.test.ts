// Seam: src/core/local-time.ts (unit: pure functions over UTC instants and IANA zones, no clock;
// ADR 0011). Proves wall-clock conversion both ways, including daylight-saving changes, and the
// YYYY-MM-DD day arithmetic the day rules build on.
import { describe, expect, it } from "vitest";

import {
  addDays,
  isValidTimeZone,
  localMinuteOfDay,
  localParts,
  parseDayKey,
  zonedTimeToUtc,
} from "../src/core/local-time.ts";

const TORONTO = "America/Toronto";

describe("localParts", () => {
  it("reads the wall clock in the given zone", () => {
    expect(localParts(Date.parse("2026-12-14T14:30:00Z"), TORONTO)).toEqual({
      year: 2026,
      month: 12,
      day: 14,
      hour: 9,
      minute: 30,
    });
  });

  it("gives midnight as hour 0, not 24", () => {
    expect(localMinuteOfDay(Date.parse("2026-12-15T05:00:00Z"), TORONTO)).toBe(0);
  });

  it("follows daylight saving time", () => {
    // Summer: UTC-4.
    expect(localParts(Date.parse("2026-07-01T13:00:00Z"), TORONTO).hour).toBe(9);
  });
});

describe("zonedTimeToUtc", () => {
  it("is the inverse of localParts on an ordinary day", () => {
    const local = { year: 2026, month: 12, day: 14, hour: 9, minute: 30 };
    expect(zonedTimeToUtc(local, TORONTO)).toBe(Date.parse("2026-12-14T14:30:00Z"));
  });

  it("finds midnight on both sides of a daylight-saving change", () => {
    // Clocks went back at 2 AM on 2026-11-01: midnight that day is still EDT (UTC-4)...
    expect(
      zonedTimeToUtc({ year: 2026, month: 11, day: 1, hour: 0, minute: 0 }, TORONTO),
    ).toBe(Date.parse("2026-11-01T04:00:00Z"));
    // ...and the next midnight is EST (UTC-5).
    expect(
      zonedTimeToUtc({ year: 2026, month: 11, day: 2, hour: 0, minute: 0 }, TORONTO),
    ).toBe(Date.parse("2026-11-02T05:00:00Z"));
  });

  it("picks the first of a repeated hour", () => {
    expect(
      zonedTimeToUtc({ year: 2026, month: 11, day: 1, hour: 1, minute: 30 }, TORONTO),
    ).toBe(Date.parse("2026-11-01T05:30:00Z"));
  });

  it("moves a skipped time past the gap", () => {
    // 2:30 AM never happened on 2026-03-08; 3:30 AM EDT is the instant an hour later.
    expect(
      zonedTimeToUtc({ year: 2026, month: 3, day: 8, hour: 2, minute: 30 }, TORONTO),
    ).toBe(Date.parse("2026-03-08T07:30:00Z"));
  });
});

describe("day keys", () => {
  it("adds days across months, years and leap days", () => {
    expect(addDays("2026-12-31", 1)).toBe("2027-01-01");
    expect(addDays("2026-03-01", -1)).toBe("2026-02-28");
    expect(addDays("2028-03-01", -1)).toBe("2028-02-29");
  });

  it("rejects malformed and impossible dates", () => {
    expect(() => parseDayKey("2026-2-1")).toThrow(RangeError);
    expect(() => parseDayKey("2026-02-30")).toThrow(RangeError);
  });

  it("knows real zones from made-up ones", () => {
    expect(isValidTimeZone(TORONTO)).toBe(true);
    expect(isValidTimeZone("Mars/Olympus_Mons")).toBe(false);
  });
});
