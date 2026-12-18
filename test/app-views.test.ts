// Seam: the app's view models in src/app/view (unit: pure functions with a fixed Clock, fed the
// Worker's day answers as fixtures). Proves what Today shows in each state of the day (no logs,
// before the window, window open, after it, Going to bed, closed with a night log), the gap and
// time formats, the Days strips, week and summaries, the entry sheet, the page transitions and when
// the shared nav shows, and how a camera failure is read.
// How the screens look is checked by CI's screen renders, not here.
import { describe, expect, it } from "vitest";

import { describeDay } from "../src/core/entry-rules.ts";
import { HOUR_MS, MINUTE_MS } from "../src/core/local-time.ts";
import type { Clock } from "../src/core/ports.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../src/core/types.ts";
import type { DayView } from "../src/app/api.ts";
import { cameraProblem } from "../src/app/camera.ts";
import { runsInstalled, signedOutView } from "../src/app/signed-out.ts";
import { swipeCommits, swipeLayout } from "../src/app/swipe.ts";
import { showsNav, swipeTarget, transitionFor } from "../src/app/transitions.ts";
import {
  buildSheet,
  buildStrips,
  buildSummary,
  buildWeek,
} from "../src/app/view/days.ts";
import {
  clockTime,
  dayLabel,
  duration,
  minuteAsClock,
} from "../src/app/view/format.ts";
import { buildToday } from "../src/app/view/today.ts";

const TZ = "America/Toronto";
const CUTOFF = DEFAULT_DAY_CUTOFF_MINUTES;
/** A Toronto local time in December (UTC-5). */
const at = (local: string) => Date.parse(`${local}-05:00`);
const clockAt = (local: string): Clock => ({ now: () => at(local) });

/** A day answer as the Worker builds it, from Toronto times on `day`. */
function dayView(
  day: string,
  entries: { time: string; note?: string; photos?: number }[],
  closedAt?: string,
): DayView {
  const stored = entries.map((e, i) => ({
    id: `${day}-e${i}`,
    startedAt: at(e.time),
    tz: TZ,
    day,
    note: e.note ?? null,
    createdAt: at(e.time),
    photos: e.photos ?? 1,
  }));
  const closed = closedAt
    ? { userId: "u", day, closedAt: at(closedAt), closedBy: "bed" as const }
    : null;
  return {
    day,
    closed: closed ? { closedAt: closed.closedAt, closedBy: closed.closedBy } : null,
    entries: describeDay(stored, closed, CUTOFF).map((item) => ({
      ...item.entry,
      name: item.name,
      gapMs: item.gapMs,
      duringTheNight: item.duringTheNight,
      photos: Array.from({ length: item.entry.photos }, (_, k) => ({
        id: `${item.entry.id}-p${k}`,
        entryId: item.entry.id,
        takenAt: item.entry.startedAt + k * 12 * MINUTE_MS,
        position: k,
        width: 1600,
        height: 1200,
        uploadedAt: k === 0 ? item.entry.startedAt : null,
        url: k === 0 ? `/api/photos/${item.entry.id}-p${k}` : null,
      })),
    })),
  };
}

const MONDAY = "2026-12-14";
const breakfastAndLunch = dayView(MONDAY, [
  { time: "2026-12-14T09:40", note: "After the gym." },
  { time: "2026-12-14T12:10", photos: 3 },
]);

describe("format", () => {
  it("writes times, durations and days the way the screens do", () => {
    expect(clockTime(at("2026-12-14T12:10"), TZ)).toBe("12:10");
    expect(clockTime(at("2026-12-14T00:05"), TZ)).toBe("12:05");
    expect(duration(48 * MINUTE_MS + 59_000)).toBe("48 min");
    expect(duration(150 * MINUTE_MS)).toBe("2h 30m");
    expect(duration(4 * HOUR_MS)).toBe("4h");
    expect(duration(-5)).toBe("0 min");
    expect(dayLabel(MONDAY)).toBe("Monday, Dec 14");
    expect(minuteAsClock(1500)).toEqual({ time: "1:00", period: "am" });
    expect(minuteAsClock(21 * 60)).toEqual({ time: "9:00", period: "pm" });
  });
});

describe("buildToday", () => {
  it("before any log: the next step is breakfast, whenever ready", () => {
    const view = buildToday(
      dayView(MONDAY, []),
      TZ,
      CUTOFF,
      clockAt("2026-12-14T08:00"),
    );
    expect(view.headline).toBe("Next: breakfast");
    expect(view.rows).toEqual([expect.objectContaining({ kind: "next", open: true })]);
  });

  it("between meals: counts down to the window 3 h after the last log", () => {
    const view = buildToday(breakfastAndLunch, TZ, CUTOFF, clockAt("2026-12-14T14:22"));
    expect(view.headline).toBe("Next: snack");
    expect(view.countdown).toEqual({ value: "48 min", around: "3:10" });
    expect(view.rows.map((r) => r.kind)).toEqual([
      "entry",
      "gap",
      "entry",
      "live",
      "next",
    ]);
    expect(view.rows[1]).toEqual({ kind: "gap", minutes: 150, label: "2h 30m" });
    expect(view.rows[3]).toMatchObject({ kind: "live", label: "2h 12m so far" });
    expect(view.rows[4]).toMatchObject({
      time: "~3:10",
      name: "Afternoon snack",
      note: "around 3:10 to 4:10",
      open: false,
    });
    expect(view.rows[2]).toMatchObject({
      name: "Lunch",
      photos: [{ url: "/api/photos/2026-12-14-e1-p0" }, { url: null }, { url: null }],
    });
  });

  it("counts down with the timings saved in Settings › Nudges (ADR 0027)", () => {
    const timing = {
      nudgeAfterMs: 2 * HOUR_MS,
      softReminderMs: 3 * HOUR_MS,
      stopAtMinutes: 0,
    };
    const view = buildToday(
      breakfastAndLunch,
      TZ,
      CUTOFF,
      clockAt("2026-12-14T13:22"),
      timing,
    );
    expect(view.countdown).toEqual({ value: "48 min", around: "2:10" });
    expect(view.rows.at(-1)).toMatchObject({
      time: "~2:10",
      note: "around 2:10 to 3:10",
    });
  });

  it("in the window: invites, never warns", () => {
    const view = buildToday(breakfastAndLunch, TZ, CUTOFF, clockAt("2026-12-14T15:15"));
    expect(view.headline).toBe("Snack time");
    expect(view.sub).toBe("Window’s open until about 4:10. No rush.");
    expect(view.rows.at(-1)).toMatchObject({ kind: "next", time: "Now", open: true });
  });

  it("after the window: still gentle, nothing is missed", () => {
    const view = buildToday(breakfastAndLunch, TZ, CUTOFF, clockAt("2026-12-14T17:00"));
    expect(view.headline).toBe("Snack time");
    expect(view.sub).toBe("Whenever you’re ready. No rush.");
  });

  it("names the next meal when the window falls in a meal window", () => {
    const view = buildToday(
      dayView(MONDAY, [{ time: "2026-12-14T08:30" }]),
      TZ,
      CUTOFF,
      clockAt("2026-12-14T10:00"),
    );
    expect(view.headline).toBe("Next: lunch");
  });

  it("from 9 PM: offers Going to bed", () => {
    const view = buildToday(breakfastAndLunch, TZ, CUTOFF, clockAt("2026-12-14T21:30"));
    expect(view.headline).toBe("Winding down");
    expect(view.showBed).toBe(true);
    expect(view.rows.at(-1)?.kind).toBe("live");
  });

  it("closed: the bed marker, then night logs under it", () => {
    const closed = dayView(
      MONDAY,
      [
        { time: "2026-12-14T12:10" },
        { time: "2026-12-14T19:20" },
        { time: "2026-12-15T00:40" },
      ],
      "2026-12-14T23:40",
    );
    const view = buildToday(closed, TZ, CUTOFF, clockAt("2026-12-15T01:00"));
    expect(view.headline).toBe("Day closed");
    expect(view.rows.map((r) => r.kind)).toEqual([
      "entry",
      "gap",
      "entry",
      "gap",
      "mark",
      "entry",
    ]);
    expect(view.rows[3]).toMatchObject({ label: "4h 20m" });
    expect(view.rows[4]).toEqual({ kind: "mark", time: "11:40", label: "Bed" });
  });

  it("closes itself at midnight when Going to bed was never tapped", () => {
    const view = buildToday(breakfastAndLunch, TZ, CUTOFF, clockAt("2026-12-15T00:30"));
    expect(view.headline).toBe("Day closed");
    expect(view.rows.at(-1)).toEqual({ kind: "mark", time: "12:00", label: "Bed" });
  });

  it("keeps a plate placeholder for an entry whose photo never started uploading", () => {
    const view = dayView(MONDAY, [{ time: "2026-12-14T09:40", photos: 0 }]);
    const today = buildToday(view, TZ, CUTOFF, clockAt("2026-12-14T10:00"));
    expect(today.rows[0]).toMatchObject({ kind: "entry", photos: [{ tone: 1 }] });
  });

  it("pages every entry with the gap after the one before", () => {
    const view = buildToday(breakfastAndLunch, TZ, CUTOFF, clockAt("2026-12-14T14:22"));
    expect(view.pages.map((p) => [p.name, p.gapLabel])).toEqual([
      ["Breakfast", undefined],
      ["Lunch", "2h 30m after breakfast"],
    ]);
  });
});

describe("Days", () => {
  const sunday = dayView("2026-12-13", [
    { time: "2026-12-13T10:30" },
    { time: "2026-12-13T14:15" },
    { time: "2026-12-14T00:50" },
  ]);
  const old = dayView("2026-12-01", [{ time: "2026-12-01T09:00" }]);
  const days = [old, sunday, breakfastAndLunch];

  it("shows one strip per day, newest first, with plain labels and gaps", () => {
    const strips = buildStrips(days, MONDAY, TZ, CUTOFF);
    expect(strips.map((s) => s.label)).toEqual(["Today", "Yesterday", "Tue, Dec 1"]);
    expect(strips[0]).toMatchObject({ meta: "9:40 am · so far", gaps: "Gap: 2h 30m" });
    expect(strips[1]).toMatchObject({
      meta: "10:30 am to 12:50 am",
      gaps: "Gaps: 3h 45m · 10h 35m",
    });
    expect(strips[1]!.logs.at(-1)?.hour).toBeCloseTo(24 + 50 / 60);
    expect(strips[2]!.gaps).toBe("One log");
  });

  it("lays out the last seven days, oldest first", () => {
    const week = buildWeek(days, MONDAY, TZ, CUTOFF);
    expect(week.map((d) => d.day)).toEqual([
      "Tue",
      "Wed",
      "Thu",
      "Fri",
      "Sat",
      "Sun",
      "Mon",
    ]);
    expect(week[5]!.hours).toHaveLength(3);
    expect(week[0]!.hours).toEqual([]);
  });

  it("summarises the week without scores", () => {
    const summary = buildSummary(days, MONDAY, TZ, CUTOFF);
    expect(summary.averageGap).toBe(duration(((225 + 635 + 150) / 3) * MINUTE_MS));
    expect(summary.rhythmNote).toBe("Your rhythm is 3 to 4 h.");
    expect(summary.firstLog).toEqual(minuteAsClock((630 + 580) / 2));
    expect(summary.lastLog).toEqual({ time: "12:50", period: "am" });
    expect(summary.logsPerDay).toBe("~3");
    expect(summary.dailyCounts).toEqual([0, 0, 0, 0, 0, 3, 2]);
  });

  it("states the rhythm from the saved timings", () => {
    const timing = { nudgeAfterMs: 2 * HOUR_MS, softReminderMs: 5 * HOUR_MS };
    expect(buildSummary(days, MONDAY, TZ, CUTOFF, timing).rhythmNote).toBe(
      "Your rhythm is 2 to 5 h.",
    );
  });

  it("opens an entry in the sheet with each photo's time", () => {
    const lunch = breakfastAndLunch.entries[1]!;
    expect(buildSheet(lunch, TZ)).toMatchObject({
      title: "Lunch",
      meta: "12:10 · 3 photos, countdown from the first",
      photos: [{ label: "12:10" }, { label: "+12 min" }, { label: "+24 min" }],
    });
    expect(buildSheet(breakfastAndLunch.entries[0]!, TZ)).toMatchObject({
      meta: "Logged at 9:40",
      note: "After the gym.",
    });
  });
});

describe("transitionFor", () => {
  it("slides tabs toward their side, pushes and pops Settings, opens the rest", () => {
    expect(transitionFor("/", "/days")).toBe("tab-r");
    expect(transitionFor("/days", "/add")).toBe("tab-r");
    expect(transitionFor("/add", "/")).toBe("tab-l");
    expect(transitionFor("/", "/settings")).toBe("push");
    expect(transitionFor("/settings", "/")).toBe("pop");
    expect(transitionFor("/signin/", "/")).toBe("open");
  });

  it("shows the shared nav on the three tabs only, and never under an overlay", () => {
    expect(["/", "/add", "/days"].map((p) => showsNav(p, false))).toEqual([
      true,
      true,
      true,
    ]);
    expect(showsNav("/settings", false)).toBe(false);
    expect(showsNav("/", true)).toBe(false);
  });
});

describe("swipeTarget", () => {
  it("swipes between Today and Days only; Add stays a button", () => {
    expect(swipeTarget("/", "left")).toBe("/days");
    expect(swipeTarget("/days", "right")).toBe("/");
    expect(swipeTarget("/", "right")).toBeNull();
    expect(swipeTarget("/days", "left")).toBeNull();
    expect(swipeTarget("/add", "right")).toBeNull();
    expect(swipeTarget("/settings", "right")).toBeNull();
  });
});

describe("page swipe", () => {
  it("moves both pages with the finger, blurring the one leaving and sharpening the one arriving", () => {
    expect(swipeLayout(-100, 400)).toEqual({
      current: {
        transform: "translateX(-100px)",
        filter: "blur(2.00px)",
        opacity: 0.9,
      },
      next: { transform: "translateX(300px)", filter: "blur(6.00px)", opacity: 0.7 },
    });
    // Swiping right brings the page on the left in.
    expect(swipeLayout(400, 400).next).toMatchObject({
      transform: "translateX(0px)",
      filter: "blur(0.00px)",
    });
  });

  it("lands on the next page past a third of the width, or on a flick its way", () => {
    expect(swipeCommits(-140, 400, 0)).toBe(true);
    expect(swipeCommits(-120, 400, 0.1)).toBe(false);
    expect(swipeCommits(-60, 400, -0.8)).toBe(true);
    expect(swipeCommits(-60, 400, 0.8)).toBe(false);
    expect(swipeCommits(-10, 400, -2)).toBe(false);
  });
});

describe("cameraProblem", () => {
  const named = (name: string) => Object.assign(new Error(name), { name });
  it("tells a refused camera from a busy, missing or unsupported one", () => {
    expect(cameraProblem(named("NotAllowedError"))).toBe("denied");
    expect(cameraProblem(named("NotReadableError"))).toBe("busy");
    expect(cameraProblem(named("NotFoundError"))).toBe("missing");
    expect(cameraProblem(named("TypeError"))).toBe("unsupported");
    expect(cameraProblem("nope")).toBe("unsupported");
  });
});

// Unit seam: the pure rule for where a signed-out visitor lands (src/app/signed-out.ts).
describe("signedOutView in the installed app", () => {
  it("opens sign-in at / instead of the landing page", () => {
    expect(signedOutView("/", true)).toBe("signin");
    expect(signedOutView("/add", true)).toBe("signin");
  });
});

describe("runsInstalled", () => {
  const tab = { standalone: false, androidAppVersion: undefined, referrer: "" };
  it("is false in a browser tab", () => {
    expect(runsInstalled(tab)).toBe(false);
  });
  it("is true in the home-screen web app and in the Android app", () => {
    expect(runsInstalled({ ...tab, standalone: true })).toBe(true);
    expect(runsInstalled({ ...tab, androidAppVersion: 3 })).toBe(true);
    expect(runsInstalled({ ...tab, referrer: "android-app://build.didi.ankr/" })).toBe(
      true,
    );
  });
});

describe("signedOutView", () => {
  it("shows the landing page at the front door", () => {
    expect(signedOutView("/")).toBe("landing");
  });
  it("sends every app page, such as the Log food shortcut, to sign-in", () => {
    expect(signedOutView("/add")).toBe("signin");
    expect(signedOutView("/days")).toBe("signin");
    expect(signedOutView("/settings")).toBe("signin");
  });
});
