// How times, durations and days read on the screens, in the voice of design/BRIEF.md: "12:10",
// "2h 30m", "48 min", "Monday, Dec 14". Pure; every time is read in an explicit time zone.

import {
  localParts,
  MINUTE_MS,
  parseDayKey,
  type DayKey,
} from "../../core/local-time.ts";

/** "12:10", "9:40": a 12-hour clock without am/pm, as the timeline shows it. */
export function clockTime(utcMs: number, tz: string): string {
  const { hour, minute } = localParts(utcMs, tz);
  return `${hour % 12 === 0 ? 12 : hour % 12}:${String(minute).padStart(2, "0")}`;
}

/** "am" or "pm" for a time. */
export function period(utcMs: number, tz: string): "am" | "pm" {
  return localParts(utcMs, tz).hour < 12 ? "am" : "pm";
}

/** "12:10 pm" */
export function clockWithPeriod(utcMs: number, tz: string): string {
  return `${clockTime(utcMs, tz)} ${period(utcMs, tz)}`;
}

/** A minute of the (extended) day as a clock: 540 → "9:00 am", 1500 → "1:00 am". */
export function minuteAsClock(minuteOfDay: number): {
  time: string;
  period: "am" | "pm";
} {
  const m = ((Math.round(minuteOfDay) % 1440) + 1440) % 1440;
  const hour = Math.floor(m / 60);
  return {
    time: `${hour % 12 === 0 ? 12 : hour % 12}:${String(m % 60).padStart(2, "0")}`,
    period: hour < 12 ? "am" : "pm",
  };
}

/**
 * A duration as the timeline writes it: "48 min" under an hour, else "2h 30m", or "4h" on the
 * hour. Rounded down to the minute; never negative.
 */
export function duration(ms: number): string {
  const minutes = Math.max(0, Math.floor(ms / MINUTE_MS));
  if (minutes < 60) return `${minutes} min`;
  const h = Math.floor(minutes / 60);
  const m = minutes % 60;
  return m === 0 ? `${h}h` : `${h}h ${m}m`;
}

const WEEKDAYS = [
  "Sunday",
  "Monday",
  "Tuesday",
  "Wednesday",
  "Thursday",
  "Friday",
  "Saturday",
];
const MONTHS = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];

/** The weekday of a day key, from 0 (Sunday). */
export function weekdayOf(day: DayKey): number {
  const { year, month, day: d } = parseDayKey(day);
  return new Date(Date.UTC(year, month - 1, d)).getUTCDay();
}

/** "Monday, Dec 14" */
export function dayLabel(day: DayKey): string {
  const { month, day: d } = parseDayKey(day);
  return `${WEEKDAYS[weekdayOf(day)]}, ${MONTHS[month - 1]} ${d}`;
}

/** "Mon" */
export function shortWeekday(day: DayKey): string {
  return WEEKDAYS[weekdayOf(day)]!.slice(0, 3);
}

/** "Sunday" within the last week, else "Mon, Dec 7". */
export function weekdayName(day: DayKey): string {
  return WEEKDAYS[weekdayOf(day)]!;
}

export function shortDayLabel(day: DayKey): string {
  const { month, day: d } = parseDayKey(day);
  return `${shortWeekday(day)}, ${MONTHS[month - 1]} ${d}`;
}
