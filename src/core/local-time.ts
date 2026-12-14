// Local wall-clock time for an instant in an IANA time zone, and back (ADR 0011). The day rules
// are written in the time Didi sees on the phone, while entries store a UTC instant (`started_at`,
// ms) plus the zone they were logged in (`tz`). This module is the only place that converts.
//
// Pure: it uses `Intl.DateTimeFormat`, which the browser, Node and Cloudflare Workers all provide
// with full time-zone data. No clock, no I/O.

/** A calendar day as `YYYY-MM-DD`, the form stored in `entries.day` and `days.day`. */
export type DayKey = string;

export interface LocalParts {
  year: number;
  /** 1 to 12. */
  month: number;
  /** 1 to 31. */
  day: number;
  /** 0 to 23. */
  hour: number;
  /** 0 to 59. */
  minute: number;
}

export const MINUTE_MS = 60_000;
export const HOUR_MS = 60 * MINUTE_MS;
export const MINUTES_PER_DAY = 24 * 60;

const formatters = new Map<string, Intl.DateTimeFormat>();

function formatterFor(tz: string): Intl.DateTimeFormat {
  let formatter = formatters.get(tz);
  if (!formatter) {
    // Throws a RangeError for an unknown zone, which is what callers should see.
    formatter = new Intl.DateTimeFormat("en-US", {
      timeZone: tz,
      hourCycle: "h23",
      year: "numeric",
      month: "numeric",
      day: "numeric",
      hour: "numeric",
      minute: "numeric",
    });
    formatters.set(tz, formatter);
  }
  return formatter;
}

/** True when `tz` is an IANA zone this runtime knows, such as `America/Toronto`. */
export function isValidTimeZone(tz: string): boolean {
  try {
    formatterFor(tz);
    return true;
  } catch {
    return false;
  }
}

/** The wall-clock date and time at instant `utcMs` in zone `tz`. */
export function localParts(utcMs: number, tz: string): LocalParts {
  const parts: Partial<Record<Intl.DateTimeFormatPartTypes, number>> = {};
  for (const part of formatterFor(tz).formatToParts(new Date(utcMs))) {
    if (part.type !== "literal") parts[part.type] = Number(part.value);
  }
  return {
    year: parts.year!,
    month: parts.month!,
    day: parts.day!,
    hour: parts.hour!,
    minute: parts.minute!,
  };
}

/** Minutes since local midnight (0 to 1439) at instant `utcMs` in zone `tz`. */
export function localMinuteOfDay(utcMs: number, tz: string): number {
  const { hour, minute } = localParts(utcMs, tz);
  return hour * 60 + minute;
}

/**
 * The UTC instant of a wall-clock time in zone `tz`. If the time falls in a daylight-saving gap
 * (it never happened), the instant just after the gap is returned; if it happened twice, the
 * first one is returned.
 */
export function zonedTimeToUtc(local: LocalParts, tz: string): number {
  const asIfUtc = Date.UTC(
    local.year,
    local.month - 1,
    local.day,
    local.hour,
    local.minute,
  );
  // Offset of the zone at a given instant, in ms (local minus UTC).
  const offsetAt = (utcMs: number): number => {
    const p = localParts(utcMs, tz);
    return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) - utcMs;
  };
  const first = asIfUtc - offsetAt(asIfUtc);
  const second = asIfUtc - offsetAt(first);
  if (first === second) return first;
  // The two guesses straddle a transition: prefer the one that really shows `local`, the earlier
  // one if both do (a repeated hour), and the later one if neither does (a skipped hour).
  const shows = (utcMs: number) => offsetAt(utcMs) + utcMs === asIfUtc;
  const [early, late] = first < second ? [first, second] : [second, first];
  if (shows(early)) return early;
  return late;
}

/** `YYYY-MM-DD` for a calendar date. */
export function toDayKey(year: number, month: number, day: number): DayKey {
  return `${String(year).padStart(4, "0")}-${String(month).padStart(2, "0")}-${String(day).padStart(2, "0")}`;
}

/** The calendar date in a `YYYY-MM-DD` key. Throws on a malformed or impossible date. */
export function parseDayKey(key: DayKey): { year: number; month: number; day: number } {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(key);
  if (!match) throw new RangeError(`Not a YYYY-MM-DD day: ${key}`);
  const [year, month, day] = [Number(match[1]), Number(match[2]), Number(match[3])];
  const check = new Date(Date.UTC(year, month - 1, day));
  if (check.getUTCMonth() !== month - 1 || check.getUTCDate() !== day) {
    throw new RangeError(`Not a real date: ${key}`);
  }
  return { year, month, day };
}

/** The day key `days` calendar days after `key` (negative for before). */
export function addDays(key: DayKey, days: number): DayKey {
  const { year, month, day } = parseDayKey(key);
  const shifted = new Date(Date.UTC(year, month - 1, day + days));
  return toDayKey(
    shifted.getUTCFullYear(),
    shifted.getUTCMonth() + 1,
    shifted.getUTCDate(),
  );
}
