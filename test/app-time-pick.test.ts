// Seam: unit, the pure rule behind Add's tappable time (src/app/view/time-pick.ts): how a clock
// time from the phone's picker becomes an instant, and which picks are refused.
import { describe, expect, it } from "vitest";

import { zonedTimeToUtc } from "../src/core/local-time.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../src/core/types.ts";
import { pickTime, timeInputValue } from "../src/app/view/time-pick.ts";

const tz = "America/Toronto";
const at = (day: number, hour: number, minute = 0) =>
  zonedTimeToUtc({ year: 2026, month: 12, day, hour, minute }, tz);
const pick = (value: string, now: number) =>
  pickTime(value, now, tz, DEFAULT_DAY_CUTOFF_MINUTES);

describe("pickTime", () => {
  it("reads an earlier time today as today", () => {
    expect(pick("12:30", at(15, 17, 52))).toEqual({ ok: true, at: at(15, 12, 30) });
  });

  it("keeps now itself", () => {
    expect(pick("17:52", at(15, 17, 52))).toEqual({ ok: true, at: at(15, 17, 52) });
  });

  it("reads a later clock time just after midnight as last night, the same app day", () => {
    expect(pick("23:40", at(16, 0, 20))).toEqual({ ok: true, at: at(15, 23, 40) });
  });

  it("refuses a time that would be yesterday's app day", () => {
    expect(pick("23:40", at(15, 17, 52))).toEqual({ ok: false, reason: "other-day" });
    expect(pick("04:30", at(15, 17, 52))).toEqual({ ok: false, reason: "other-day" });
  });

  it("refuses what isn't a time", () => {
    expect(pick("", at(15, 17))).toEqual({ ok: false, reason: "invalid" });
    expect(pick("25:00", at(15, 17))).toEqual({ ok: false, reason: "invalid" });
  });
});

describe("timeInputValue", () => {
  it("pads hours and minutes", () => {
    expect(timeInputValue(at(15, 9, 5), tz)).toBe("09:05");
  });
});
