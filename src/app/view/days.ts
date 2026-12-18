// What Days shows, from the days with entries in a range (Rhythm's Days: Photos and Trends).
// Pure: names and gaps come from the Worker's answer (src/core); this only shapes them.

import type { NudgeTiming } from "../../core/alerts.ts";
import type { DayStripProps } from "../../../components/day-strip/DayStrip.js";
import type { SheetPhoto } from "../../../components/entry-sheet/EntrySheet.js";
import type { TrendSummaryProps } from "../../../components/trend-summary/TrendSummary.js";
import type { WeekDay } from "../../../components/week-dots/WeekDots.js";
import { minutesIntoDay } from "../../core/day-rules.ts";
import {
  NEXT_WINDOW_CLOSES_AFTER_MS,
  NEXT_WINDOW_OPENS_AFTER_MS,
} from "../../core/entry-rules.ts";
import { addDays, HOUR_MS, MINUTE_MS, type DayKey } from "../../core/local-time.ts";
import type { DayEntryView, DayView } from "../api.ts";
import {
  clockTime,
  clockWithPeriod,
  duration,
  minuteAsClock,
  shortDayLabel,
  shortWeekday,
  weekdayName,
} from "./format.ts";
import { photoOf, photosOf } from "./photos.ts";

export type DayStripData = Omit<DayStripProps, "onOpenLog">;

function label(day: DayKey, today: DayKey): string {
  if (day === today) return "Today";
  if (day === addDays(today, -1)) return "Yesterday";
  if (day >= addDays(today, -6)) return weekdayName(day);
  return shortDayLabel(day);
}

function gapsOf(entries: DayEntryView[]): number[] {
  return entries.flatMap((e) => (e.gapMs === null ? [] : [e.gapMs]));
}

/** One strip per day, newest first. */
export function buildStrips(
  days: DayView[],
  today: DayKey,
  tz: string,
  cutoffMinutes: number,
): DayStripData[] {
  return [...days]
    .filter((d) => d.entries.length > 0)
    .sort((a, b) => (a.day < b.day ? 1 : -1))
    .map((d) => {
      const first = d.entries[0]!;
      const last = d.entries.at(-1)!;
      const gaps = gapsOf(d.entries).map(duration);
      return {
        label: label(d.day, today),
        meta:
          d.day === today
            ? `${clockWithPeriod(first.startedAt, first.tz || tz)} · so far`
            : `${clockWithPeriod(first.startedAt, first.tz || tz)} to ${clockWithPeriod(last.startedAt, last.tz || tz)}`,
        gaps:
          gaps.length === 0
            ? "One log"
            : `${gaps.length === 1 ? "Gap" : "Gaps"}: ${gaps.join(" · ")}`,
        logs: d.entries.map((e) => ({
          id: e.id,
          hour: minutesIntoDay(e.startedAt, e.tz || tz, cutoffMinutes) / 60,
          time: clockTime(e.startedAt, e.tz || tz),
          name: e.name,
          photos: photosOf(e.photos),
        })),
      };
    });
}

/** The seven days ending `today`, each with its logs' times. */
export function buildWeek(
  days: DayView[],
  today: DayKey,
  tz: string,
  cutoffMinutes: number,
): WeekDay[] {
  const byDay = new Map(days.map((d) => [d.day, d]));
  return Array.from({ length: 7 }, (_, i) => {
    const day = addDays(today, i - 6);
    const entries = byDay.get(day)?.entries ?? [];
    return {
      day: shortWeekday(day),
      hours: entries.map(
        (e) => minutesIntoDay(e.startedAt, e.tz || tz, cutoffMinutes) / 60,
      ),
    };
  });
}

const average = (values: number[]) =>
  values.reduce((sum, v) => sum + v, 0) / Math.max(1, values.length);

/** The week's summaries. Gentle numbers only: no scores and no targets. */
export function buildSummary(
  days: DayView[],
  today: DayKey,
  tz: string,
  cutoffMinutes: number,
  timing?: Pick<NudgeTiming, "nudgeAfterMs" | "softReminderMs">,
): TrendSummaryProps {
  const week = Array.from({ length: 7 }, (_, i) => addDays(today, i - 6));
  const inWeek = days.filter((d) => week.includes(d.day) && d.entries.length > 0);
  const gaps = inWeek.flatMap((d) => gapsOf(d.entries));
  const minute = (e: DayEntryView) =>
    minutesIntoDay(e.startedAt, e.tz || tz, cutoffMinutes);
  // Today is still going, so its first log counts but its last does not.
  const firsts = inWeek.map((d) => minute(d.entries[0]!));
  const lasts = inWeek
    .filter((d) => d.day !== today)
    .map((d) => minute(d.entries.at(-1)!));
  const counts = week.map(
    (day) => days.find((d) => d.day === day)?.entries.length ?? 0,
  );
  const fullDays = inWeek.filter((d) => d.day !== today);
  const none = { time: "–", period: "" };
  return {
    averageGap: gaps.length ? duration(average(gaps)) : "–",
    rhythmNote: `Your rhythm is ${(timing?.nudgeAfterMs ?? NEXT_WINDOW_OPENS_AFTER_MS) / HOUR_MS} to ${(timing?.softReminderMs ?? NEXT_WINDOW_CLOSES_AFTER_MS) / HOUR_MS} h.`,
    firstLog: firsts.length ? minuteAsClock(average(firsts)) : none,
    lastLog: lasts.length ? minuteAsClock(average(lasts)) : none,
    logsPerDay: fullDays.length
      ? `~${Math.round(average(fullDays.map((d) => d.entries.length)))}`
      : "–",
    dailyCounts: counts,
  };
}

/** The bottom sheet for one entry. */
export function buildSheet(entry: DayEntryView, tz: string) {
  const time = clockTime(entry.startedAt, entry.tz || tz);
  const n = entry.photos.length;
  const sorted = [...entry.photos].sort((a, b) => a.position - b.position);
  const photos: SheetPhoto[] = sorted.map((p, i) => ({
    ...photoOf(p, i),
    label:
      i === 0
        ? clockTime(p.takenAt, entry.tz || tz)
        : `+${Math.max(0, Math.round((p.takenAt - sorted[0]!.takenAt) / MINUTE_MS))} min`,
  }));
  return {
    title: entry.name,
    meta:
      n > 1 ? `${time} · ${n} photos, countdown from the first` : `Logged at ${time}`,
    note: entry.note ?? "",
    photos,
  };
}
