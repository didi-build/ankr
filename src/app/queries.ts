// The server reads the pages share, named once so a page and the shell's prefetch use the same
// cache key (./data-cache.ts, ADR 0023).

import { addDays, type DayKey } from "../core/local-time.ts";
import type { AnkrApi, DayView } from "./api.ts";
import type { Query } from "./data-cache.ts";

/** How far back Days looks, in days. */
export const DAYS_BACK = 28;

/** One day's entries (Today). */
export function dayQuery(api: AnkrApi, day: DayKey): Query<DayView> {
  return { key: `day:${day}`, load: () => api.day(day) };
}

/** The last DAYS_BACK days up to `today` (Days). */
export function recentDaysQuery(api: AnkrApi, today: DayKey): Query<DayView[]> {
  const from = addDays(today, -(DAYS_BACK - 1));
  return { key: `days:${from}:${today}`, load: () => api.days(from, today) };
}
