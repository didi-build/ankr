// When Ankr nudges you to eat, and what the nudge says (ADR 0021). Shared by the Worker's cron
// job, which sends the nudge that is due, and by Today, which shows when the next one comes, so the
// two never disagree.
//
// The rules Didi settled on the nudges canvas (2026-12-15):
// - Morning: one nudge at 9:30 if nothing is logged yet. The only nudge set by the clock.
// - After a log: a nudge when the next window opens (+3 h), a follow-up at +4 h, then a long-gap
//   nudge every hour from +5 h, firmer each time. Logging anything starts over from that log.
// - Each nudge can be snoozed once, by 30 minutes; a snooze never holds back the next nudge.
// - Buttons: Log food, plus In 30 min; Going to bed replaces In 30 min once the dinner window has
//   ended (9:30 pm). A nudge already snoozed has no second In 30 min.
// - No nudges once the day is closed (Going to bed, or its midnight auto-close).
//
// Pure: time comes in as UTC ms; no I/O.

import { autoCloseAt, minutesIntoDay } from "./day-rules.ts";
import {
  DINNER,
  nameEntries,
  NEXT_WINDOW_CLOSES_AFTER_MS,
  NEXT_WINDOW_OPENS_AFTER_MS,
  sortEntries,
  type EntryName,
} from "./entry-rules.ts";
import {
  type DayKey,
  HOUR_MS,
  MINUTE_MS,
  parseDayKey,
  zonedTimeToUtc,
} from "./local-time.ts";
import type { ClosedDay, Entry } from "./types.ts";

/** The morning nudge, when nothing is logged yet: 9:30, the ideal day's first meal. */
export const MORNING_NUDGE_MINUTES = 9 * 60 + 30;
/** Long-gap nudges start this long after the last log, then come every hour. */
export const LONG_GAP_AFTER_MS = 5 * HOUR_MS;
export const SNOOZE_MS = 30 * MINUTE_MS;

export type NudgeKind = "morning" | "window" | "follow-up" | "long-gap";
/** The buttons, in order: "log" opens Log food, "snooze" is In 30 min, "bed" is Going to bed. */
export type NudgeAction = "log" | "snooze" | "bed";

export interface Nudge {
  /**
   * Names this nudge within its day, such as "window:<entry id>" or "long-gap:<entry id>:6". A
   * snooze is recorded against it, and the sender sends each id once (see `sendId`).
   */
  id: string;
  kind: NudgeKind;
  /** UTC ms the nudge was first due. */
  dueAt: number;
  title: string;
  body: string;
  actions: NudgeAction[];
  /**
   * What the sender records as sent: the id, with ":again" when it comes back after its snooze.
   * A new value means the phone should buzz.
   */
  sendId: string;
}

/** The one snooze the person used, if any: on which nudge, and until when. */
export interface Snooze {
  nudgeId: string;
  until: number;
}

export interface NudgeInput {
  day: DayKey;
  /** The day's entries, any order. */
  entries: ReadonlyArray<Pick<Entry, "id" | "startedAt" | "tz">>;
  closed: ClosedDay | null;
  /** The person's time zone now, for the morning nudge and the end of the day. */
  tz: string;
  cutoffMinutes: number;
  snooze: Snooze | null;
  now: number;
}

export interface NudgePlan {
  /** The nudge to show now, or null (none due, snoozed, or the day is over). */
  current: Nudge | null;
  /** UTC ms of the next time a nudge will show or come back, or null when none will today. */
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
    const dueAt = zonedTimeToUtc(
      {
        year,
        month,
        day,
        hour: Math.floor(MORNING_NUDGE_MINUTES / 60),
        minute: MORNING_NUDGE_MINUTES % 60,
      },
      input.tz,
    );
    return dueAt < endsAt ? [{ id: "morning", kind: "morning", dueAt, hours: 0 }] : [];
  }
  const from = last.startedAt;
  const out: Slot[] = [
    {
      id: `window:${last.id}`,
      kind: "window",
      dueAt: from + NEXT_WINDOW_OPENS_AFTER_MS,
      hours: 3,
    },
    {
      id: `follow-up:${last.id}`,
      kind: "follow-up",
      dueAt: from + NEXT_WINDOW_CLOSES_AFTER_MS,
      hours: 4,
    },
  ];
  for (
    let hours = LONG_GAP_AFTER_MS / HOUR_MS;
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

/** What is due now, and when the next nudge comes. */
export function planNudges(input: NudgeInput): NudgePlan {
  const endsAt = input.closed
    ? input.closed.closedAt
    : autoCloseAt(input.day, input.tz);
  if (input.now >= endsAt) return { current: null, nextAt: null };
  const all = slots(input, endsAt);
  const due = all.filter((slot) => slot.dueAt <= input.now).at(-1);
  const upcoming = all.find((slot) => slot.dueAt > input.now)?.dueAt ?? null;
  const earliest = (...times: (number | null)[]) => {
    const real = times.filter((t): t is number => t !== null && t < endsAt);
    return real.length ? Math.min(...real) : null;
  };
  if (!due) return { current: null, nextAt: upcoming };

  const snoozed = input.snooze?.nudgeId === due.id ? input.snooze : null;
  if (snoozed && input.now < snoozed.until) {
    return { current: null, nextAt: earliest(snoozed.until, upcoming) };
  }
  return {
    current: worded(due, input, snoozed !== null),
    nextAt: upcoming,
  };
}

/** "lunch", "an afternoon snack": a name as it reads after "Time for". */
function asFood(name: EntryName): string {
  const lower = name.toLowerCase();
  if (name === "Breakfast" || name === "Lunch" || name === "Dinner") return lower;
  return /^[aeiou]/.test(lower) ? `an ${lower}` : `a ${lower}`;
}

function worded(slot: Slot, input: NudgeInput, wasSnoozed: boolean): Nudge {
  const entries = sortEntries([...input.entries]);
  const names = nameEntries(entries, input.cutoffMinutes);
  const coming = nameEntries(
    [...entries, { startedAt: slot.dueAt, tz: input.tz }],
    input.cutoffMinutes,
  ).at(-1)!;
  const since = names.at(-1)?.toLowerCase() ?? "";
  const evening = minutesIntoDay(input.now, input.tz, input.cutoffMinutes) >= DINNER.to;
  const actions: NudgeAction[] = ["log"];
  if (evening) actions.push("bed");
  else if (!wasSnoozed) actions.push("snooze");

  let title: string;
  let body: string;
  switch (slot.kind) {
    case "morning":
      title = "Time for breakfast";
      body = "Good morning. Eat something to start your day on track.";
      break;
    case "window":
      title = evening ? `Time for ${asFood(coming)}?` : `Time for ${asFood(coming)}`;
      body = evening
        ? `It's been about 3 hours since ${since}. Eat something, or heading to bed?`
        : `It's been about 3 hours since ${since}. Eat something to stay on track.`;
      break;
    case "follow-up":
      title = `Still time for ${asFood(coming)}`;
      body = `It's been about 4 hours since ${since}. Even a snack helps you stay on track.`;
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
    sendId: wasSnoozed ? `${slot.id}:again` : slot.id,
  };
}

/**
 * Whether In 30 min may snooze `nudge` now: it is the nudge showing, and it hasn't been snoozed.
 * Returns the snooze to store, or null.
 */
export function snoozeNudge(
  plan: NudgePlan,
  nudgeId: string,
  now: number,
): Snooze | null {
  const nudge = plan.current;
  if (!nudge || nudge.id !== nudgeId || !nudge.actions.includes("snooze")) return null;
  return { nudgeId, until: now + SNOOZE_MS };
}
