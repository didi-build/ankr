// Which day a log belongs to, and when a day closes (ADR 0011, rules 1 to 4). Shared by the phone
// (provisional day, Today's state) and the Worker (the stored `day`), so the two never disagree.
//
// Ankr's day is not clock midnight. It starts at the first log, and a log before the cutoff
// (5 AM by default) still counts for the previous day. It ends at Going to bed, or closes itself at
// midnight if Going to bed was never tapped; that auto-close is checked when the app next opens,
// not by a scheduled job. A log after the close and before the cutoff still counts for the closed
// day, shown under the bedtime marker as "during the night", and does not reopen it.
//
// Pure: time comes in as UTC ms or through the `Clock` port; no I/O.

import {
  addDays,
  type DayKey,
  localMinuteOfDay,
  localParts,
  MINUTES_PER_DAY,
  parseDayKey,
  toDayKey,
  zonedTimeToUtc,
} from "./local-time.ts";
import type { Clock } from "./ports.ts";
import type { ClosedDay } from "./types.ts";

/** Going to bed is offered from 9 PM local time. */
export const GOING_TO_BED_FROM_MINUTES = 21 * 60;

/**
 * The day a log at `utcMs` counts for: its local calendar date in `tz`, or the date before when the
 * local time is earlier than the cutoff (`cutoffMinutes` after midnight).
 */
export function dayFor(utcMs: number, tz: string, cutoffMinutes: number): DayKey {
  const local = localParts(utcMs, tz);
  const key = toDayKey(local.year, local.month, local.day);
  return local.hour * 60 + local.minute < cutoffMinutes ? addDays(key, -1) : key;
}

/**
 * Minutes since the start of the log's own day, on a clock that runs past midnight: 9:00 is 540,
 * and 1:00 before the cutoff is 1500 (25:00). Used to order and name logs within one day.
 */
export function minutesIntoDay(
  utcMs: number,
  tz: string,
  cutoffMinutes: number,
): number {
  const minute = localMinuteOfDay(utcMs, tz);
  return minute < cutoffMinutes ? minute + MINUTES_PER_DAY : minute;
}

/** The instant `day` closes on its own if Going to bed is never tapped: the midnight that ends it. */
export function autoCloseAt(day: DayKey, tz: string): number {
  const next = parseDayKey(addDays(day, 1));
  return zonedTimeToUtc({ ...next, hour: 0, minute: 0 }, tz);
}

/**
 * Whether Today offers Going to bed for `day` now: the day is still open, it is the day a log right
 * now would count for, and it is 9 PM or later.
 */
export function canGoToBed(
  day: DayKey,
  closed: ClosedDay | null,
  tz: string,
  cutoffMinutes: number,
  clock: Clock,
): boolean {
  if (closed) return false;
  const now = clock.now();
  return (
    dayFor(now, tz, cutoffMinutes) === day &&
    minutesIntoDay(now, tz, cutoffMinutes) >= GOING_TO_BED_FROM_MINUTES &&
    now < autoCloseAt(day, tz)
  );
}

/** The close record for tapping Going to bed now. */
export function goToBed(userId: string, day: DayKey, clock: Clock): ClosedDay {
  return { userId, day, closedAt: clock.now(), closedBy: "bed" };
}

/**
 * The midnight auto-close for `day`, if it is due and the day is not closed yet; otherwise null.
 * Called when the app opens. `closedAt` is the midnight itself, not the time of the check, so logs
 * made after midnight and before the cutoff show as "during the night".
 */
export function autoCloseIfDue(
  userId: string,
  day: DayKey,
  closed: ClosedDay | null,
  tz: string,
  clock: Clock,
): ClosedDay | null {
  if (closed) return null;
  const midnight = autoCloseAt(day, tz);
  return clock.now() >= midnight
    ? { userId, day, closedAt: midnight, closedBy: "auto" }
    : null;
}

/**
 * Whether a log that counts for a closed day was made after it closed ("during the night"). Such a
 * log is shown under the bedtime marker, starts no countdown, and does not reopen the day.
 */
export function isDuringTheNight(startedAt: number, closed: ClosedDay | null): boolean {
  return closed !== null && startedAt > closed.closedAt;
}
