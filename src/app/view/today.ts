// What Today shows, from one day's answer and the clock (ADR 0011; Rhythm's Today states):
//
//   no logs yet          "Next: breakfast", with an open window to log the first meal
//   before the window    "Next: snack", counting down to when the window opens
//   in or after window   "Snack time", gently; nothing is ever "missed"
//   9 PM on              "Winding down", with Going to bed
//   closed               "Day closed" at bed, night logs under the bedtime marker
//
// Pure: names, gaps and windows come from src/core; this only shapes them for the screen.

import type { NudgeTiming } from "../../core/alerts.ts";
import type { PagerEntry } from "../../../components/entry-pager/EntryPager.js";
import type { TimelineRow } from "../../../components/timeline/Timeline.js";
import { autoCloseAt, canGoToBed } from "../../core/day-rules.ts";
import {
  countdown,
  nameEntries,
  nextWindowForDay,
  type EntryName,
} from "../../core/entry-rules.ts";
import { MINUTE_MS } from "../../core/local-time.ts";
import type { Clock } from "../../core/ports.ts";
import type { ClosedDay } from "../../core/types.ts";
import type { DayEntryView, DayView } from "../api.ts";
import { clockTime, dayLabel, duration } from "./format.ts";
import { nextNudgeAt } from "./nudges.ts";
import { photosOf } from "./photos.ts";

export interface TodayView {
  dateLabel: string;
  headline: string;
  countdown?: { value: string; around: string };
  sub?: string;
  showBed: boolean;
  rows: TimelineRow[];
  pages: PagerEntry[];
}

/** "Next: snack" says "snack" for any snack name, and the meal's own name otherwise. */
function shortName(name: EntryName): string {
  return name.endsWith("snack") ? "snack" : name.toLowerCase();
}

function capitalised(word: string): string {
  return word.charAt(0).toUpperCase() + word.slice(1);
}

/** The day's close: the stored one, or the midnight auto-close once it is due (ADR 0011). */
export function effectiveClose(
  view: DayView,
  tz: string,
  clock: Clock,
): ClosedDay | null {
  if (view.closed) return { userId: "", day: view.day, ...view.closed };
  const midnight = autoCloseAt(view.day, tz);
  return clock.now() >= midnight
    ? { userId: "", day: view.day, closedAt: midnight, closedBy: "auto" }
    : null;
}

function entryRow(entry: DayEntryView, tz: string): TimelineRow {
  return {
    kind: "entry",
    id: entry.id,
    time: clockTime(entry.startedAt, entry.tz || tz),
    name: entry.name,
    note: entry.note ?? "",
    photos: photosOf(entry.photos),
  };
}

/** Entries with the gap rows between them. */
function entryRows(entries: DayEntryView[], tz: string): TimelineRow[] {
  const rows: TimelineRow[] = [];
  entries.forEach((entry, index) => {
    if (index > 0) {
      const gap = entry.startedAt - entries[index - 1]!.startedAt;
      rows.push({ kind: "gap", minutes: gap / MINUTE_MS, label: duration(gap) });
    }
    rows.push(entryRow(entry, tz));
  });
  return rows;
}

/** The pager's pages: every entry, with the gap after the one before it. */
export function pagerPages(view: DayView, tz: string): PagerEntry[] {
  return view.entries.map((entry, index) => {
    const before = view.entries[index - 1];
    return {
      id: entry.id,
      time: clockTime(entry.startedAt, entry.tz || tz),
      dateLabel: dayLabel(view.day),
      name: entry.name,
      note: entry.note ?? "",
      photos: photosOf(entry.photos),
      gapLabel: before
        ? `${duration(entry.startedAt - before.startedAt)} after ${before.name.toLowerCase()}`
        : undefined,
    };
  });
}

export function buildToday(
  view: DayView,
  tz: string,
  cutoffMinutes: number,
  clock: Clock,
  /** Settings › Nudges (ADR 0027); the defaults when not known yet. */
  timing?: NudgeTiming,
): TodayView {
  const now = clock.now();
  const base = { dateLabel: dayLabel(view.day), pages: pagerPages(view, tz) };
  const closed = effectiveClose(view, tz, clock);
  const day = view.entries.filter((e) => !e.duringTheNight);
  const night = view.entries.filter((e) => e.duringTheNight);

  if (closed) {
    const rows = entryRows(day, tz);
    const last = day.at(-1);
    if (last) {
      const gap = closed.closedAt - last.startedAt;
      rows.push({ kind: "gap", minutes: gap / MINUTE_MS, label: duration(gap) });
    }
    rows.push({ kind: "mark", time: clockTime(closed.closedAt, tz), label: "Bed" });
    rows.push(...night.map((e) => entryRow(e, tz)));
    return {
      ...base,
      headline: "Day closed",
      sub: "Sleep well. A late snack still counts toward today.",
      showBed: false,
      rows,
    };
  }

  if (day.length === 0) {
    return {
      ...base,
      headline: "Next: breakfast",
      sub: "Your day starts with your first log.",
      showBed: false,
      rows: [
        {
          kind: "next",
          time: "Now",
          name: "Breakfast",
          note: "whenever you’re ready",
          open: true,
        },
      ],
    };
  }

  const last = day.at(-1)!;
  const rows = entryRows(day, tz);
  const since = now - last.startedAt;
  rows.push({
    kind: "live",
    minutes: since / MINUTE_MS,
    label: `${duration(since)} so far`,
  });

  if (canGoToBed(view.day, null, tz, cutoffMinutes, clock)) {
    return {
      ...base,
      headline: "Winding down",
      sub: "A small snack is welcome, or call it a day.",
      showBed: true,
      rows,
    };
  }

  const window = nextWindowForDay(day, null, timing)!;
  const nextName = nameEntries(
    [...day, { startedAt: window.opensAt, tz: last.tz || tz }],
    cutoffMinutes,
  ).at(-1)!;
  const opens = clockTime(window.opensAt, tz);
  const closes = clockTime(window.closesAt, tz);
  const phase = countdown(window, clock);

  if (phase.phase === "before") {
    // The nudge comes from the same rules the Android app rings (ADR 0022): the window's opening.
    const nudgeAt = nextNudgeAt(view, tz, cutoffMinutes, now, timing) ?? window.opensAt;
    rows.push({
      kind: "next",
      time: `~${opens}`,
      name: nextName,
      note: `around ${opens} to ${closes}`,
      open: false,
    });
    return {
      ...base,
      headline: `Next: ${shortName(nextName)}`,
      countdown: { value: duration(phase.msUntilOpen), around: clockTime(nudgeAt, tz) },
      showBed: false,
      rows,
    };
  }

  rows.push({
    kind: "next",
    time: "Now",
    name: nextName,
    note: "whenever you’re ready",
    open: true,
  });
  return {
    ...base,
    headline: `${capitalised(shortName(nextName))} time`,
    sub:
      phase.phase === "open"
        ? `Window’s open until about ${closes}. No rush.`
        : "Whenever you’re ready. No rush.",
    showBed: false,
    rows,
  };
}
