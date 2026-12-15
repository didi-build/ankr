// The link a nudge's Going to bed button opens: /?bed=<day> (ADR 0022).

import { parseDayKey, type DayKey } from "../../core/local-time.ts";

/** The day to close from a page address's query, or null when there is none or it isn't a day. */
export function bedDayFrom(search: string): DayKey | null {
  const day = new URLSearchParams(search).get("bed");
  if (day === null) return null;
  try {
    parseDayKey(day);
    return day;
  } catch {
    return null;
  }
}
