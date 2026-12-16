// The nudge list the web app hands the Android app (ADR 0022), shaped from one day's answer.
//
// Pure: the rules live in src/core/nudges.ts; this only feeds them a day and wraps the result in
// the message the Android app reads. Today's "next nudge at" comes from the same rules.

import {
  daySchedule,
  planNudges,
  type NudgeInput,
  type ScheduledNudge,
} from "../../core/nudges.ts";
import { addDays, type DayKey } from "../../core/local-time.ts";
import type { DayView } from "../api.ts";

/** What the Android app receives on the postMessage channel. Version 1 of the contract. */
export interface NudgeMessage {
  type: "ankr.nudges";
  version: 1;
  /** Every nudge still to come today, earliest first. */
  nudges: ScheduledNudge[];
  /** The next day's 9:30 morning nudge, rung only if no new list replaces this one first. */
  tomorrowMorning: ScheduledNudge;
}

function inputFor(
  view: DayView,
  tz: string,
  cutoffMinutes: number,
  now: number,
): NudgeInput {
  return {
    day: view.day,
    entries: view.entries,
    closed: view.closed ? { userId: "", day: view.day, ...view.closed } : null,
    tz,
    cutoffMinutes,
    now,
  };
}

/** The message for the Android app: the rest of `view`'s day, and tomorrow's morning nudge. */
export function nudgeMessage(
  view: DayView,
  tz: string,
  cutoffMinutes: number,
  now: number,
): NudgeMessage {
  const tomorrow: DayKey = addDays(view.day, 1);
  const { nudges, tomorrowMorning } = daySchedule(
    inputFor(view, tz, cutoffMinutes, now),
    tomorrow,
  );
  return { type: "ankr.nudges", version: 1, nudges, tomorrowMorning };
}

/** UTC ms of the next nudge today, or null when none will come. */
export function nextNudgeAt(
  view: DayView,
  tz: string,
  cutoffMinutes: number,
  now: number,
): number | null {
  return planNudges(inputFor(view, tz, cutoffMinutes, now)).nextAt;
}
