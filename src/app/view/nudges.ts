// Today's "next nudge at", from the same rules (src/core/nudges.ts) the server uses for the
// Android app's list (GET /api/nudges, ADR 0025). Pure.

import type { NudgeTiming } from "../../core/alerts.ts";
import { planNudges, type NudgeInput } from "../../core/nudges.ts";
import type { DayView } from "../api.ts";

function inputFor(
  view: DayView,
  tz: string,
  cutoffMinutes: number,
  now: number,
  timing?: NudgeTiming,
): NudgeInput {
  return {
    day: view.day,
    entries: view.entries,
    closed: view.closed ? { userId: "", day: view.day, ...view.closed } : null,
    tz,
    cutoffMinutes,
    now,
    timing,
  };
}

/** UTC ms of the next nudge today, or null when none will come. */
export function nextNudgeAt(
  view: DayView,
  tz: string,
  cutoffMinutes: number,
  now: number,
  timing?: NudgeTiming,
): number | null {
  return planNudges(inputFor(view, tz, cutoffMinutes, now, timing)).nextAt;
}
