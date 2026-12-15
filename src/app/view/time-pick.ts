// The time on Add's review, changed by hand ("I ate at 12:30, I'm only logging it now").
//
// The phone's time picker gives a clock time with no date. It is read as the latest such time
// that is not after `now`, so 11:40 pm picked at 12:20 am means last night, and a log is never in
// the future (the API refuses those). It must also fall in the same app day as `now` (days end at
// the cutoff, ADR 0011), so an entry can't be moved into a day that has already ended.

import { dayFor } from "../../core/day-rules.ts";
import { HOUR_MS, localParts, zonedTimeToUtc } from "../../core/local-time.ts";

export type PickedTime =
  { ok: true; at: number } | { ok: false; reason: "other-day" | "invalid" };

/** `value` is an `<input type="time">` value, "HH:MM". */
export function pickTime(
  value: string,
  now: number,
  tz: string,
  cutoffMinutes: number,
): PickedTime {
  const match = /^(\d{2}):(\d{2})$/.exec(value);
  if (!match) return { ok: false, reason: "invalid" };
  const hour = Number(match[1]);
  const minute = Number(match[2]);
  if (hour > 23 || minute > 59) return { ok: false, reason: "invalid" };
  const today = localParts(now, tz);
  let at = zonedTimeToUtc({ ...today, hour, minute }, tz);
  if (at > now) {
    const yesterday = localParts(at - 24 * HOUR_MS, tz);
    at = zonedTimeToUtc({ ...yesterday, hour, minute }, tz);
  }
  if (dayFor(at, tz, cutoffMinutes) !== dayFor(now, tz, cutoffMinutes)) {
    return { ok: false, reason: "other-day" };
  }
  return { ok: true, at };
}

/** The "HH:MM" an `<input type="time">` shows for an instant. */
export function timeInputValue(utcMs: number, tz: string): string {
  const { hour, minute } = localParts(utcMs, tz);
  return `${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}`;
}
