// When Ankr nudges you to eat, and what the nudge says (ADR 0022). The web app hands the day's
// whole list (`daySchedule`) to the Android app, which rings each one on the phone, offline too;
// Today uses `planNudges` to say when the next one comes, so the two never disagree.
//
// The rules Didi settled on the nudges canvas (2026-12-15):
// - Morning: one nudge at 9:30 if nothing is logged yet, or 30 minutes after waking up on a day
//   that starts later (ADR 0053). The only nudge set by the clock.
// - After a log: a nudge when the next window opens (+3 h), a follow-up at +4 h, then a long-gap
//   nudge every hour from +5 h, firmer each time. Logging anything starts over from that log.
// - Each nudge can be snoozed once, by 30 minutes; a snooze never holds back the next nudge. The
//   Android app keeps the snooze, so it works offline; it brings the nudge back without In 30 min.
// - Buttons: Log food, plus In 30 min; Going to bed replaces In 30 min once the dinner window has
//   ended (9:30 pm).
// - No nudges once the day is closed (Going to bed, or its midnight auto-close).
//
// Pure: time comes in as UTC ms; no I/O.

import { DEFAULT_TIMING, wholeHours, type NudgeTiming } from "./alerts.ts";
import { autoCloseAt, minutesIntoDay } from "./day-rules.ts";
import { DINNER, nameEntries, sortEntries, type EntryName } from "./entry-rules.ts";
import {
  addDays,
  type DayKey,
  HOUR_MS,
  MINUTE_MS,
  parseDayKey,
  zonedTimeToUtc,
} from "./local-time.ts";
import { type Routines, wakeMinutesFor, wakesOn } from "./routines.ts";
import type { ClosedDay, Entry } from "./types.ts";

/** The morning nudge, when nothing is logged yet: 9:30, the ideal day's first meal. */
export const MORNING_NUDGE_MINUTES = 9 * 60 + 30;
/** On a day that starts later, the morning nudge waits this long after waking up (ADR 0053). */
export const MORNING_NUDGE_AFTER_WAKE_MINUTES = 30;
/** Long-gap nudges start an hour after the soft reminder, then come every hour. */
export const LONG_GAP_AFTER_SOFT_MS = HOUR_MS;
export const SNOOZE_MS = 30 * MINUTE_MS;

/** When the first meal is due on a day woken up to at `wakeMinutes` (null: no wake alarm). */
export function firstMealAfter(wakeMinutes: number | null): number {
  if (wakeMinutes === null) return MORNING_NUDGE_MINUTES;
  const awake = wakeMinutes + MORNING_NUDGE_AFTER_WAKE_MINUTES;
  // Never past midnight, where the day ends.
  return Math.min(Math.max(MORNING_NUDGE_MINUTES, awake), 24 * 60 - 1);
}

/** When the first meal is due on `day`, in minutes after midnight. */
export function firstMealMinutes(routines: Routines | null, day: DayKey): number {
  return firstMealAfter(
    routines && wakesOn(routines, day) ? wakeMinutesFor(routines, day) : null,
  );
}

export type NudgeKind = "morning" | "window" | "follow-up" | "long-gap";
/** The buttons, in order: "log" opens Log food, "snooze" is In 30 min, "bed" is Going to bed. */
export type NudgeAction = "log" | "snooze" | "bed";

export interface Nudge {
  /**
   * Names this nudge within its day, such as "window:<entry id>" or "long-gap:<entry id>:6".
   */
  id: string;
  kind: NudgeKind;
  /** UTC ms the nudge was first due. */
  dueAt: number;
  title: string;
  body: string;
  actions: NudgeAction[];
}

export interface NudgeInput {
  day: DayKey;
  /** The day's entries, any order. */
  entries: ReadonlyArray<Pick<Entry, "id" | "startedAt" | "tz">>;
  closed: ClosedDay | null;
  /** The person's time zone now, for the morning nudge and the end of the day. */
  tz: string;
  cutoffMinutes: number;
  now: number;
  /** Settings › Nudges (ADR 0027). Absent: the defaults, 3 h, 4 h and 12:00 am. */
  timing?: NudgeTiming;
  /** Settings › My rhythm, for when each day starts. Absent: not set up, so 9:30. */
  routines?: Routines | null;
}

export interface NudgePlan {
  /** The nudge due now, or null (none due yet, or the day is over). */
  current: Nudge | null;
  /** UTC ms of the next nudge, or null when none will come today. */
  nextAt: number | null;
}

interface Slot {
  id: string;
  kind: NudgeKind;
  dueAt: number;
  /** Whole hours since the last log, for the words; 0 for the morning nudge. */
  hours: number;
}

/** The day's nudge times, earliest first, up to (not including) the day's end. */
function slots(input: NudgeInput, endsAt: number): Slot[] {
  const entries = sortEntries([...input.entries]);
  const last = entries.at(-1);
  if (!last) {
    const { year, month, day } = parseDayKey(input.day);
    const minutes = firstMealMinutes(input.routines ?? null, input.day);
    const dueAt = zonedTimeToUtc(
      {
        year,
        month,
        day,
        hour: Math.floor(minutes / 60),
        minute: minutes % 60,
      },
      input.tz,
    );
    return dueAt < endsAt ? [{ id: "morning", kind: "morning", dueAt, hours: 0 }] : [];
  }
  const from = last.startedAt;
  const { nudgeAfterMs, softReminderMs } = input.timing ?? DEFAULT_TIMING;
  const out: Slot[] = [
    {
      id: `window:${last.id}`,
      kind: "window",
      dueAt: from + nudgeAfterMs,
      hours: wholeHours(nudgeAfterMs),
    },
    {
      id: `follow-up:${last.id}`,
      kind: "follow-up",
      dueAt: from + softReminderMs,
      hours: wholeHours(softReminderMs),
    },
  ];
  for (
    let hours = wholeHours(softReminderMs + LONG_GAP_AFTER_SOFT_MS);
    from + hours * HOUR_MS < endsAt;
    hours++
  ) {
    out.push({
      id: `long-gap:${last.id}:${hours}`,
      kind: "long-gap",
      dueAt: from + hours * HOUR_MS,
      hours,
    });
  }
  return out.filter((slot) => slot.dueAt < endsAt);
}

/**
 * When the day's nudges end: at Going to bed (or the midnight auto-close), or earlier at Settings'
 * "Stop nudges at". A stop time before the day cutoff (1 am with a 5 am cutoff) is that night's.
 */
export function nudgesEndAt(input: NudgeInput): number {
  const dayEnd = input.closed
    ? input.closed.closedAt
    : autoCloseAt(input.day, input.tz);
  const stopAt = (input.timing ?? DEFAULT_TIMING).stopAtMinutes;
  if (stopAt === 0) return dayEnd;
  const date = parseDayKey(
    stopAt < input.cutoffMinutes ? addDays(input.day, 1) : input.day,
  );
  const stop = zonedTimeToUtc(
    { ...date, hour: Math.floor(stopAt / 60), minute: stopAt % 60 },
    input.tz,
  );
  return Math.min(dayEnd, stop);
}

/** What is due now, and when the next nudge comes. */
export function planNudges(input: NudgeInput): NudgePlan {
  const endsAt = nudgesEndAt(input);
  if (input.now >= endsAt) return { current: null, nextAt: null };
  const all = slots(input, endsAt);
  const due = all.filter((slot) => slot.dueAt <= input.now).at(-1);
  const upcoming = all.find((slot) => slot.dueAt > input.now)?.dueAt ?? null;
  return { current: due ? worded(due, input) : null, nextAt: upcoming };
}

/** "3 hours", "1 hour". */
const hoursWord = (hours: number) => (hours === 1 ? "1 hour" : `${hours} hours`);

/** "lunch", "an afternoon snack": a name as it reads after "Time for". */
function asFood(name: EntryName): string {
  const lower = name.toLowerCase();
  if (name === "Breakfast" || name === "Lunch" || name === "Dinner") return lower;
  return /^[aeiou]/.test(lower) ? `an ${lower}` : `a ${lower}`;
}

function worded(slot: Slot, input: NudgeInput): Nudge {
  const entries = sortEntries([...input.entries]);
  const names = nameEntries(entries, input.cutoffMinutes);
  const coming = nameEntries(
    [...entries, { startedAt: slot.dueAt, tz: input.tz }],
    input.cutoffMinutes,
  ).at(-1)!;
  const since = names.at(-1)?.toLowerCase() ?? "";
  // Going to bed is offered from the end of the dinner window, judged at the nudge's own time.
  const evening =
    minutesIntoDay(slot.dueAt, input.tz, input.cutoffMinutes) >= DINNER.to;
  const actions: NudgeAction[] = ["log"];
  actions.push(evening ? "bed" : "snooze");

  let title: string;
  let body: string;
  switch (slot.kind) {
    case "morning":
      title = `Time for ${asFood(coming)}`;
      body =
        coming === "Breakfast"
          ? "Good morning. Eat something to start your day on track."
          : "Eat something to start your day on track.";
      break;
    case "window":
      title = evening ? `Time for ${asFood(coming)}?` : `Time for ${asFood(coming)}`;
      body = evening
        ? `It's been about ${hoursWord(slot.hours)} since ${since}. Eat something, or heading to bed?`
        : `It's been about ${hoursWord(slot.hours)} since ${since}. Eat something to stay on track.`;
      break;
    case "follow-up":
      title = `Still time for ${asFood(coming)}`;
      body = `It's been about ${hoursWord(slot.hours)} since ${since}. Even a snack helps you stay on track.`;
      break;
    case "long-gap":
      if (slot.hours === 5) {
        title = "Time to eat";
        body = `It's been 5 hours since ${since}. Your body needs fuel to stay steady.`;
      } else if (slot.hours === 6) {
        title = "Please eat something soon";
        body = `6 hours since ${since}. Even something small counts right now.`;
      } else {
        title = "Let's eat now";
        body = `It's been ${slot.hours} hours. Grab whatever's easiest, then snap it.`;
      }
      break;
  }
  return {
    id: slot.id,
    kind: slot.kind,
    dueAt: slot.dueAt,
    title,
    body,
    actions,
  };
}

/** One nudge for the Android app to ring at `at` (UTC ms), as handed over by `daySchedule`. */
export interface ScheduledNudge {
  id: string;
  at: number;
  title: string;
  body: string;
  /** The buttons. "snooze" (In 30 min) works once: the nudge comes back with the others only. */
  actions: NudgeAction[];
  /**
   * The log the nudge counts from, so the full-screen alert can show the live gap ("3h 12m since
   * breakfast") and its rail. Null for the morning nudge, which comes before any log.
   */
  since: { at: number; name: EntryName } | null;
}

/**
 * Every nudge still to come for the day, earliest first: the phone schedules them all and needs
 * nothing more until the next log, so they ring with no network. The day's nudges stop at its end;
 * `tomorrowMorning` is the morning nudge for the next day, rung only if nothing replaces the list first.
 */
export function daySchedule(
  input: NudgeInput,
  tomorrow: DayKey,
  wholeDay = false,
): { nudges: ScheduledNudge[]; tomorrowMorning: ScheduledNudge } {
  const full: NudgeInput = input;
  const endsAt = nudgesEndAt(input);
  const nudges =
    input.now >= endsAt
      ? []
      : slots(full, endsAt)
          .filter((slot) => wholeDay || slot.dueAt > input.now)
          .map((slot) => toRingFor(slot, full, input.day));
  const next: NudgeInput = { ...full, day: tomorrow, entries: [], closed: null };
  const morning = slots(next, autoCloseAt(tomorrow, input.tz))[0]!;
  return { nudges, tomorrowMorning: toRingFor(morning, next, tomorrow) };
}

function toRingFor(slot: Slot, input: NudgeInput, day: DayKey): ScheduledNudge {
  const nudge = worded(slot, input);
  const entries = sortEntries([...input.entries]);
  const last = entries.at(-1);
  const since = last
    ? { at: last.startedAt, name: nameEntries(entries, input.cutoffMinutes).at(-1)! }
    : null;
  return {
    id: `${day}:${nudge.id}`,
    at: slot.dueAt,
    title: nudge.title,
    body: nudge.body,
    actions: nudge.actions,
    since,
  };
}

/**
 * The nudge list the Android app rings from (ADR 0022, version 1). The app fetches it from
 * `GET /api/nudges` (ADR 0025); it is the same whether the page or the server builds it.
 */
export interface NudgeMessage {
  type: "ankr.nudges";
  version: 1;
  /** Every nudge still to come today, earliest first. */
  nudges: ScheduledNudge[];
  /** The next day's morning nudge, rung only if no new list replaces this one first. */
  tomorrowMorning: ScheduledNudge;
}

/**
 * The list for `input`'s day: the rest of its nudges, and the next day's morning nudge. With
 * `wholeDay`, the day's past nudges stay in it too, so the list changes only when a log, Going to
 * bed or a new day changes the plan; the app rings only the nudges still to come.
 */
export function nudgeMessage(input: NudgeInput, wholeDay = false): NudgeMessage {
  const { nudges, tomorrowMorning } = daySchedule(
    input,
    addDays(input.day, 1),
    wholeDay,
  );
  return { type: "ankr.nudges", version: 1, nudges, tomorrowMorning };
}
