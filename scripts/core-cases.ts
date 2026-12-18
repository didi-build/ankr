// The shared test cases for the day and gap rules (ADR 0029, decision 6). The server's rules in
// src/core are the source of truth; this script runs them over a fixed set of inputs and writes
// the answers to test/fixtures/core-cases.json. The Flutter app's tests (app/test/core_cases_test.dart)
// check that its Dart port gives the same answers, and test/core-cases.test.ts fails when the file
// is out of date with src/core.
//
//   node scripts/core-cases.ts     rewrite the file after changing a rule in src/core, then commit

import { writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import {
  autoCloseAt,
  autoCloseIfDue,
  canGoToBed,
  dayFor,
  isDuringTheNight,
  minutesIntoDay,
} from "../src/core/day-rules.ts";
import {
  countdown,
  describeDay,
  gapsBetween,
  nameEntries,
  nextWindowForDay,
  offersJoinLastEntry,
} from "../src/core/entry-rules.ts";
import {
  addDays,
  localMinuteOfDay,
  localParts,
  type LocalParts,
  zonedTimeToUtc,
} from "../src/core/local-time.ts";
import type { ClosedDay } from "../src/core/types.ts";

export const CORE_CASES_PATH = fileURLToPath(
  new URL("../test/fixtures/core-cases.json", import.meta.url),
);

const ZONES = [
  "America/Toronto",
  "Europe/London",
  "Asia/Kolkata",
  "Pacific/Auckland",
  "America/Los_Angeles",
];
const CUTOFFS = [300, 0, 240];
const MIN = 60_000;
const HOUR = 60 * MIN;

/** Local wall-clock times worth checking: ordinary hours, the cutoff edges and DST changes. */
const LOCAL_TIMES: LocalParts[] = [
  { year: 2026, month: 12, day: 14, hour: 0, minute: 0 },
  { year: 2026, month: 12, day: 14, hour: 4, minute: 59 },
  { year: 2026, month: 12, day: 14, hour: 5, minute: 0 },
  { year: 2026, month: 12, day: 14, hour: 9, minute: 30 },
  { year: 2026, month: 12, day: 14, hour: 21, minute: 0 },
  { year: 2026, month: 12, day: 14, hour: 23, minute: 59 },
  { year: 2026, month: 12, day: 31, hour: 23, minute: 30 },
  { year: 2027, month: 1, day: 1, hour: 2, minute: 15 },
  { year: 2028, month: 2, day: 29, hour: 12, minute: 0 },
  // Spring forward (Toronto, Los Angeles: 2:00 to 3:00 on 2027-03-14; London 2027-03-28 1:00).
  { year: 2027, month: 3, day: 14, hour: 2, minute: 30 },
  { year: 2027, month: 3, day: 14, hour: 3, minute: 0 },
  { year: 2027, month: 3, day: 28, hour: 1, minute: 30 },
  // Fall back (Toronto 2027-11-07 1:00 to 2:00 twice; Auckland 2027-04-04 2:00 to 3:00 twice).
  { year: 2027, month: 11, day: 7, hour: 1, minute: 30 },
  { year: 2027, month: 4, day: 4, hour: 2, minute: 30 },
  // Auckland spring forward (2027-09-26 2:00 to 3:00).
  { year: 2027, month: 9, day: 26, hour: 2, minute: 30 },
];

const DAY_KEYS = ["2026-12-14", "2026-12-31", "2028-02-28", "2027-03-13", "2027-11-06"];

/** A day of logs: local times (hour, minute) on 2026-12-14, some after midnight. */
const DAYS_OF_LOGS: Array<Array<[number, number, number]>> = [
  // [hour, minute, day offset]
  [
    [8, 10, 0],
    [12, 0, 0],
    [12, 40, 0],
    [15, 20, 0],
    [18, 30, 0],
    [22, 15, 0],
  ],
  [
    [11, 45, 0],
    [13, 0, 0],
    [17, 30, 0],
    [21, 30, 0],
    [1, 10, 1],
  ],
  [[10, 0, 0]],
  [
    [6, 0, 0],
    [11, 29, 0],
    [14, 29, 0],
    [14, 30, 0],
    [23, 59, 0],
    [4, 59, 1],
  ],
];

function entriesFor(tz: string, logs: Array<[number, number, number]>) {
  return logs.map(([hour, minute, offset], index) => ({
    id: `e${index}`,
    tz,
    startedAt: zonedTimeToUtc(
      { year: 2026, month: 12, day: 14 + offset, hour, minute },
      tz,
    ),
  }));
}

export function buildCoreCases() {
  const instants = ZONES.flatMap((tz) =>
    LOCAL_TIMES.map((local) => ({ tz, utcMs: zonedTimeToUtc(local, tz), local })),
  );

  const localTime = {
    localParts: instants.flatMap(({ utcMs }) =>
      ZONES.map((tz) => ({ utcMs, tz, out: localParts(utcMs, tz) })),
    ),
    localMinuteOfDay: instants.map(({ utcMs, tz }) => ({
      utcMs,
      tz,
      out: localMinuteOfDay(utcMs, tz),
    })),
    zonedTimeToUtc: instants.map(({ local, tz, utcMs }) => ({ local, tz, out: utcMs })),
    addDays: DAY_KEYS.flatMap((key) =>
      [-400, -1, 0, 1, 2, 31, 366].map((days) => ({
        key,
        days,
        out: addDays(key, days),
      })),
    ),
  };

  const dayRules = {
    dayFor: instants.flatMap(({ utcMs, tz }) =>
      CUTOFFS.map((cutoff) => ({ utcMs, tz, cutoff, out: dayFor(utcMs, tz, cutoff) })),
    ),
    minutesIntoDay: instants.flatMap(({ utcMs, tz }) =>
      CUTOFFS.map((cutoff) => ({
        utcMs,
        tz,
        cutoff,
        out: minutesIntoDay(utcMs, tz, cutoff),
      })),
    ),
    autoCloseAt: ZONES.flatMap((tz) =>
      DAY_KEYS.map((day) => ({ day, tz, out: autoCloseAt(day, tz) })),
    ),
    canGoToBed: ZONES.flatMap((tz) =>
      instants
        .filter((i) => i.tz === tz)
        .flatMap(({ utcMs }) =>
          [null, closedAt("2026-12-14", utcMs - HOUR)].flatMap((closed) =>
            ["2026-12-14", "2026-12-13"].map((day) => ({
              day,
              closed,
              tz,
              cutoff: 300,
              now: utcMs,
              out: canGoToBed(day, closed, tz, 300, { now: () => utcMs }),
            })),
          ),
        ),
    ),
    autoCloseIfDue: ZONES.flatMap((tz) =>
      instants
        .filter((i) => i.tz === tz)
        .flatMap(({ utcMs }) =>
          [null, closedAt("2026-12-14", utcMs)].map((closed) => ({
            day: "2026-12-14",
            closed,
            tz,
            now: utcMs,
            out: autoCloseIfDue("u", "2026-12-14", closed, tz, { now: () => utcMs }),
          })),
        ),
    ),
    isDuringTheNight: [
      { startedAt: 1000, closed: null },
      { startedAt: 1000, closed: closedAt("2026-12-14", 999) },
      { startedAt: 1000, closed: closedAt("2026-12-14", 1000) },
      { startedAt: 1000, closed: closedAt("2026-12-14", 1001) },
    ].map((c) => ({ ...c, out: isDuringTheNight(c.startedAt, c.closed) })),
  };

  const days = ZONES.flatMap((tz) => DAYS_OF_LOGS.map((logs) => entriesFor(tz, logs)));
  const first = days[0]![0]!.startedAt;
  const timings = [undefined, { nudgeAfterMs: 2 * HOUR, softReminderMs: 150 * MIN }];
  const entryRules = {
    nameEntries: days.flatMap((entries) =>
      CUTOFFS.map((cutoff) => ({ entries, cutoff, out: nameEntries(entries, cutoff) })),
    ),
    gapsBetween: days.map((entries) => ({ entries, out: gapsBetween(entries) })),
    nextWindowForDay: [[], ...days].flatMap((entries) =>
      [null, closedAt("2026-12-14", first)].flatMap((closed) =>
        timings.map((timing) => ({
          // Newest first, to show the rule sorts before taking the last entry.
          entries: [...entries].reverse(),
          closed,
          timing: timing ?? null,
          out: nextWindowForDay([...entries].reverse(), closed, timing),
        })),
      ),
    ),
    countdown: [-1, 0, 1, 3 * HOUR - 1, 3 * HOUR, 4 * HOUR - 1, 4 * HOUR, 9 * HOUR].map(
      (after) => {
        const window = { opensAt: first + 3 * HOUR, closesAt: first + 4 * HOUR };
        return {
          window,
          now: first + after,
          out: countdown(window, { now: () => first + after }),
        };
      },
    ),
    offersJoinLastEntry: ZONES.flatMap((tz) => {
      const startedAt = zonedTimeToUtc(
        { year: 2026, month: 12, day: 14, hour: 23, minute: 30 },
        tz,
      );
      const last = { startedAt, day: dayFor(startedAt, tz, 300) };
      return [-MIN, 0, 30 * MIN, 60 * MIN, 60 * MIN + 1, 6 * HOUR].flatMap((after) =>
        CUTOFFS.map((cutoff) => ({
          last,
          takenAt: startedAt + after,
          tz,
          cutoff,
          out: offersJoinLastEntry(last, startedAt + after, tz, cutoff),
        })),
      );
    }),
    describeDay: days.flatMap((entries) =>
      [
        null,
        closedAt("2026-12-14", entries[Math.floor(entries.length / 2)]!.startedAt),
      ].map((closed) => ({
        entries: [...entries].reverse(),
        closed,
        cutoff: 300,
        out: describeDay([...entries].reverse(), closed, 300).map((item) => ({
          id: item.entry.id,
          name: item.name,
          gapMs: item.gapMs,
          duringTheNight: item.duringTheNight,
        })),
      })),
    ),
  };

  return { localTime, dayRules, entryRules };
}

function closedAt(day: string, at: number): ClosedDay {
  return { userId: "u", day, closedAt: at, closedBy: "bed" };
}

export function coreCasesJson(): string {
  return `${JSON.stringify(buildCoreCases(), null, 1)}\n`;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  writeFileSync(CORE_CASES_PATH, coreCasesJson());
  console.log(`Wrote ${CORE_CASES_PATH}`);
}
