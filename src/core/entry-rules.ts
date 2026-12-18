// What Today and Days show about the entries of one day, derived on each read and never stored
// (ADR 0011, rules 5 to 9): each entry's name, the gap since the entry before it, the next eating
// window, and whether a new photo is offered as part of the last entry.
//
// Every time here is an entry's first photo (`startedAt`), read in the entry's own time zone, so a
// day that crosses time zones still names each meal by the clock Didi saw. The windows below are a
// first guess; tuning them is a code change with tests, no migration.
//
// Pure: time comes in as UTC ms or through the `Clock` port; no I/O.

import type { NudgeTiming } from "./alerts.ts";
import { dayFor, isDuringTheNight, minutesIntoDay } from "./day-rules.ts";
import { HOUR_MS, MINUTE_MS } from "./local-time.ts";
import type { Clock } from "./ports.ts";
import type { ClosedDay, Entry } from "./types.ts";

export type MealName = "Breakfast" | "Lunch" | "Dinner";
export type SnackName =
  "Morning snack" | "Afternoon snack" | "Evening snack" | "Late snack";
export type EntryName = MealName | SnackName;

/** Minutes into the day (see `minutesIntoDay`); `to` is exclusive. */
interface Window {
  from: number;
  to: number;
}

/** Breakfast: the day's first log, if it is before 11:30. */
export const BREAKFAST_BEFORE = 11 * 60 + 30;
/** Lunch: the first log from 11:30 to before 2:30 PM. */
export const LUNCH: Window = { from: 11 * 60 + 30, to: 14 * 60 + 30 };
/** Dinner: the first log from 5:30 PM to before 9:30 PM. */
export const DINNER: Window = { from: 17 * 60 + 30, to: 21 * 60 + 30 };

/** Snack names by time: Morning before noon, Afternoon before 5:30 PM, Evening before midnight. */
const SNACKS: ReadonlyArray<{ before: number; name: SnackName }> = [
  { before: 12 * 60, name: "Morning snack" },
  { before: 17 * 60 + 30, name: "Afternoon snack" },
  { before: 24 * 60, name: "Evening snack" },
];

/** The countdown targets 3 to 4 hours after the last entry's first photo. */
export const NEXT_WINDOW_OPENS_AFTER_MS = 3 * HOUR_MS;
export const NEXT_WINDOW_CLOSES_AFTER_MS = 4 * HOUR_MS;

/** A photo this close after the last entry's first photo is offered as part of it. */
export const JOIN_LAST_ENTRY_WITHIN_MS = 60 * MINUTE_MS;

const inWindow = (minute: number, window: Window) =>
  minute >= window.from && minute < window.to;

function snackName(minute: number): SnackName {
  return SNACKS.find((snack) => minute < snack.before)?.name ?? "Late snack";
}

/** Entries oldest first (ties by id, so the order is always the same). */
export function sortEntries<T extends Pick<Entry, "id" | "startedAt">>(
  entries: T[],
): T[] {
  return [...entries].sort(
    (a, b) => a.startedAt - b.startedAt || a.id.localeCompare(b.id),
  );
}

/**
 * Names for the entries of one day, in the order given (oldest first). The day's first log is
 * Breakfast if it is before 11:30; the first log in the lunch window is Lunch and the first in the
 * dinner window is Dinner. Any other log is a snack named by its time, so a second log in a meal
 * window is a snack, not a second Lunch.
 */
export function nameEntries(
  entries: ReadonlyArray<Pick<Entry, "startedAt" | "tz">>,
  cutoffMinutes: number,
): EntryName[] {
  let hadLunch = false;
  let hadDinner = false;
  return entries.map((entry, index) => {
    const minute = minutesIntoDay(entry.startedAt, entry.tz, cutoffMinutes);
    if (index === 0 && minute < BREAKFAST_BEFORE) return "Breakfast";
    if (!hadLunch && inWindow(minute, LUNCH)) {
      hadLunch = true;
      return "Lunch";
    }
    if (!hadDinner && inWindow(minute, DINNER)) {
      hadDinner = true;
      return "Dinner";
    }
    return snackName(minute);
  });
}

/**
 * The gap before each entry (oldest first): ms since the previous entry's first photo, or null for
 * the day's first entry.
 */
export function gapsBetween(
  entries: ReadonlyArray<Pick<Entry, "startedAt">>,
): (number | null)[] {
  return entries.map((entry, index) =>
    index === 0 ? null : entry.startedAt - entries[index - 1]!.startedAt,
  );
}

export interface EatingWindow {
  /** UTC ms. */
  opensAt: number;
  /** UTC ms. */
  closesAt: number;
}

/**
 * The next eating window after an entry whose first photo was at `startedAt`: it opens with the
 * nudge and closes with the soft reminder (Settings › Nudges, ADR 0027; 3 h and 4 h by default).
 */
export function nextWindowAfter(
  startedAt: number,
  timing?: Pick<NudgeTiming, "nudgeAfterMs" | "softReminderMs">,
): EatingWindow {
  return {
    opensAt: startedAt + (timing?.nudgeAfterMs ?? NEXT_WINDOW_OPENS_AFTER_MS),
    closesAt: startedAt + (timing?.softReminderMs ?? NEXT_WINDOW_CLOSES_AFTER_MS),
  };
}

/**
 * Today's next window: after the last entry, or null when there is nothing to count down to (no
 * entries yet, or the day is closed).
 */
export function nextWindowForDay(
  entries: ReadonlyArray<Pick<Entry, "id" | "startedAt">>,
  closed: ClosedDay | null,
  timing?: Pick<NudgeTiming, "nudgeAfterMs" | "softReminderMs">,
): EatingWindow | null {
  if (closed || entries.length === 0) return null;
  const last = sortEntries([...entries]).at(-1)!;
  return nextWindowAfter(last.startedAt, timing);
}

export type Countdown =
  /** Before the window: time until it opens. */
  | { phase: "before"; msUntilOpen: number }
  /** In the window: time until it closes. */
  | { phase: "open"; msUntilClose: number }
  /** After the window: time since it closed. */
  | { phase: "after"; msSinceClose: number };

/** Where now falls against an eating window. `opensAt` is inside the window, `closesAt` is not. */
export function countdown(window: EatingWindow, clock: Clock): Countdown {
  const now = clock.now();
  if (now < window.opensAt)
    return { phase: "before", msUntilOpen: window.opensAt - now };
  if (now < window.closesAt)
    return { phase: "open", msUntilClose: window.closesAt - now };
  return { phase: "after", msSinceClose: now - window.closesAt };
}

/**
 * Whether a photo taken at `takenAt` is offered as part of the last entry ("Add to 12:10 meal"):
 * it is at most an hour after that entry's first photo, not before it, and counts for the same
 * day.
 */
export function offersJoinLastEntry(
  last: Pick<Entry, "startedAt" | "day">,
  takenAt: number,
  tz: string,
  cutoffMinutes: number,
): boolean {
  const after = takenAt - last.startedAt;
  return (
    after >= 0 &&
    after <= JOIN_LAST_ENTRY_WITHIN_MS &&
    dayFor(takenAt, tz, cutoffMinutes) === last.day
  );
}

export interface TimelineItem<T> {
  entry: T;
  name: EntryName;
  /** ms since the previous entry's first photo; null for the first entry. */
  gapMs: number | null;
  /** Made after Going to bed (or the auto-close): shown under the bedtime marker. */
  duringTheNight: boolean;
}

/**
 * One day's timeline as Today and Days show it: entries oldest first, each with its name, gap and
 * whether it was made during the night.
 */
export function describeDay<T extends Pick<Entry, "id" | "startedAt" | "tz">>(
  entries: T[],
  closed: ClosedDay | null,
  cutoffMinutes: number,
): TimelineItem<T>[] {
  const sorted = sortEntries(entries);
  const names = nameEntries(sorted, cutoffMinutes);
  const gaps = gapsBetween(sorted);
  return sorted.map((entry, index) => ({
    entry,
    name: names[index]!,
    gapMs: gaps[index]!,
    duringTheNight: isDuringTheNight(entry.startedAt, closed),
  }));
}
