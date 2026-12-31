// The shared test cases for the day, gap and nudge rules (ADR 0029, decision 6). The server's rules in
// src/core are the source of truth; this script runs them over a fixed set of inputs and writes
// the answers to test/fixtures/core-cases.json. The Flutter app's tests (app/test/core_cases_test.dart)
// check that its Dart port gives the same answers, and test/core-cases.test.ts fails when the file
// is out of date with src/core.
//
//   node scripts/core-cases.ts     rewrite the file after changing a rule in src/core, then commit

import { writeFileSync } from "node:fs";
import {
  alertsFrom,
  type AlertSettings,
  canStep,
  DEFAULT_ALERTS,
  effectiveChannels,
  nudgeTiming,
  setAlarms,
  setNotifications,
  setNotificationWay,
  setNudges,
  stepTiming,
  validTiming,
} from "../src/core/alerts.ts";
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
  type DayKey,
  localMinuteOfDay,
  localParts,
  type LocalParts,
  zonedTimeToUtc,
} from "../src/core/local-time.ts";
import { nudgeMessage, type NudgeInput, planNudges } from "../src/core/nudges.ts";
import {
  appliesOn,
  type Commitment,
  commitmentsOn,
  DEFAULT_ROUTINES,
  isoWeekday,
  paceMinutes,
  PREP_ID,
  ringMinutes,
  routinesFrom,
  syncShared,
  type Routines,
  type RoutineTask,
  type SharedRoutine,
  type TaskField,
  snoozeFor,
  taskRisks,
  validRoutines,
  wakesOn,
  wakeMinutesFor,
  rings,
  ALERT_STYLES,
} from "../src/core/routines.ts";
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

  return {
    localTime,
    dayRules,
    entryRules,
    alerts: alertCases(),
    nudges: nudgeCases(),
    routines: routineCases(),
  };
}

function routineCases() {
  // The gym with all five tasks its own, as it was saved before the starter routine (ADR 0036).
  const starterGym = DEFAULT_ROUTINES.commitments[0]!;
  const gym: Commitment = {
    ...starterGym,
    uses: [],
    tasks: starterGym.tasks
      .filter((t) => t.id !== PREP_ID)
      .map(({ id, name, minutes, items }) => ({ id, name, minutes, items })),
  };
  const weekdays = 0b0011111;
  // A Wednesday, just once: the gym is off that day and the wake alarm is earlier.
  const movie: Commitment = {
    id: "movie",
    name: "Movie",
    startMinutes: 15 * 60,
    endMinutes: 16 * 60,
    days: 0,
    bufferMinutes: 5,
    on: true,
    tasks: [{ id: "shower", name: "Shower", minutes: 20, items: [] }],
    uses: [],
    style: "alarm",
    vibrate: true,
    tripMinutes: 30,
    date: "2026-12-16",
    skips: ["gym"],
    wakeMinutes: 6 * 60 + 40,
  };
  const setUp: Routines = {
    wake: {
      on: true,
      minutes: 7 * 60 + 45,
      days: weekdays | 0b0100000,
      // Tuesday at 7:00 and Saturday at 9:00; the other days at the usual 7:45.
      byDay: [null, 7 * 60, null, null, null, 9 * 60, null],
      style: "alarm",
      vibrate: true,
    },
    paused: false,
    commitments: [
      { ...gym, days: 0b0010101 },
      {
        id: "standup",
        name: "Team call",
        startMinutes: 8 * 60 + 15,
        endMinutes: 8 * 60 + 30,
        days: weekdays,
        bufferMinutes: 0,
        on: true,
        tasks: [
          {
            id: "laptop",
            name: "Open my laptop",
            minutes: 2,
            items: ["Charger", "Headphones"],
          },
        ],
        uses: [],
        style: "notification",
        vibrate: false,
      },
      { ...gym, id: "off", name: "Swim", on: false, days: 0b1111111 },
    ],
    shared: [],
    starterGiven: true,
  };
  // Saved before the starter routine: the flag is missing.
  const before = (commitments: Commitment[], shared: SharedRoutine[] = []) => ({
    wake: setUp.wake,
    paused: setUp.paused,
    commitments,
    shared,
  });
  // "Getting ready", shared by the gym and meeting friends (ADR 0033).
  const step = (id: string, name: string, minutes: number, items: string[] = []) => ({
    id,
    name,
    minutes,
    items,
  });
  const gettingReady: SharedRoutine = {
    id: "ready",
    name: "Getting ready",
    tasks: [
      step("teeth", "Brush teeth", 3),
      step("face", "Rinse face", 2),
      step("clothes", "Put on clothes", 5, ["Watch"]),
    ],
  };
  const linked = (id: string, changed: TaskField[] = []) => ({
    ...gettingReady.tasks.find((t) => t.id === id)!,
    link: { routineId: "ready", changed },
  });
  const using = (tasks: RoutineTask[], leftOut: string[] = []): Commitment => ({
    ...gym,
    tasks,
    uses: [{ routineId: "ready", leftOut }],
  });
  const bottle = step("bottle", "Fill my water bottle", 2);
  const bag = step("bag", "Pack my gym bag", 5, ["Towel"]);
  const share = (
    commitments: Commitment[],
    shared: SharedRoutine[] = [gettingReady],
  ): Routines => ({ ...setUp, commitments, shared });
  const steps = (...tasks: RoutineTask[]): SharedRoutine[] => [
    { ...gettingReady, tasks },
  ];
  const [teeth, face, clothes] = gettingReady.tasks as [
    RoutineTask,
    RoutineTask,
    RoutineTask,
  ];
  const floss = step("floss", "Floss", 2);
  // The gym's own order, with the clothes worded for the gym and its own tasks in between.
  const mixed = [
    linked("face"),
    bottle,
    { ...linked("clothes", ["name"]), name: "Put on gym clothes" },
    linked("teeth"),
    bag,
  ];
  const prep = (minutes: number) => step("prep", "Mental preparation", minutes);
  // Rings 2 minutes into the day.
  const early: Commitment = {
    ...gym,
    startMinutes: 12,
    endMinutes: 60,
    bufferMinutes: 5,
    tasks: [bag],
  };
  const syncs: [string, Routines][] = [
    ["nothing shared", setUp],
    ["a routine just added goes first, in its order", share([using([bottle, bag])])],
    ["an own order and wording stay", share([using(mixed)])],
    [
      "a changed step reaches every commitment, except what was changed just there",
      share(
        [
          using(mixed),
          { ...using([linked("clothes")], ["teeth", "face"]), id: "friends" },
        ],
        steps(teeth, face, step("clothes", "Get dressed", 7, ["Watch", "Belt"])),
      ),
    ],
    [
      "minutes and items changed just there stay",
      share([
        using([
          linked("teeth"),
          linked("face"),
          { ...linked("clothes", ["minutes", "items"]), minutes: 9, items: [] },
        ]),
      ]),
    ],
    [
      "a step left out stays out",
      share([using([linked("teeth"), bag], ["face", "clothes"])]),
    ],
    [
      "a new step lands after the step before it",
      share([using(mixed)], steps(teeth, face, floss, clothes)),
    ],
    [
      "a new first step lands before the one after it",
      share(
        [using([bottle, linked("teeth"), linked("face"), linked("clothes")])],
        [{ ...gettingReady, tasks: [floss, teeth, face, clothes] }],
      ),
    ],
    [
      "a commitment's own task with a step's id stays, and the step isn't added twice",
      share([using([bag, { ...teeth, name: "Brush my teeth" }])]),
    ],
    [
      "a step gone from the routine leaves",
      share([using(mixed)], steps(teeth, clothes)),
    ],
    [
      "a left-out step gone from the routine is forgotten",
      share(
        [using([linked("teeth"), linked("clothes")], ["face"])],
        steps(teeth, clothes),
      ),
    ],
    [
      "a routine gone leaves its steps as the commitment's own",
      share([using(mixed)], []),
    ],
    [
      "a routine no longer used here leaves its steps too",
      share([{ ...using(mixed), uses: [] }]),
    ],
    [
      "Mental preparation goes back to the top, and a new list takes its minutes",
      {
        ...setUp,
        commitments: [
          { ...gym, tasks: [bag, prep(8), bottle] },
          { ...gym, id: "choir", tasks: [bag] },
        ],
      },
    ],
    [
      "nothing to get ready, nothing to prepare for",
      {
        ...setUp,
        commitments: [
          { ...gym, tasks: [prep(8)] },
          { ...gym, id: "choir", tasks: [] },
        ],
      },
    ],
    [
      "no Mental preparation on a full list, or where it would ring the day before",
      {
        ...setUp,
        commitments: [
          {
            ...gym,
            tasks: Array.from({ length: 20 }, (_, i) => step(`t${i}`, "Step", 1)),
          },
          { ...early, id: "early" },
          {
            ...early,
            id: "one-day",
            startMinutes: 600,
            endMinutes: 660,
            dayTimes: { "2026-12-16": early.startMinutes },
          },
        ],
      },
    ],
  ];
  const sent: unknown[] = [
    null,
    {},
    [],
    DEFAULT_ROUTINES,
    setUp,
    share([using(mixed, ["floss"])]),
    // The starter routine, for settings from before it: made from the gym's own steps...
    before(setUp.commitments),
    // ...with their order, words, minutes and items here,
    before([
      {
        ...gym,
        tasks: [
          bag,
          { ...gym.tasks[1]!, name: "Get dressed", minutes: 7, items: ["Watch"] },
          bottle,
          { ...gym.tasks[0]!, minutes: 4 },
        ],
      },
    ]),
    // from the one step left,
    before([{ ...gym, tasks: [bag, gym.tasks[1]!] }]),
    // used by nothing when neither step is there, or no gym,
    before([{ ...gym, tasks: [bag] }]),
    before([setUp.commitments[1]!]),
    // and not at all once a routine was made, or the starter was deleted.
    before([using(mixed)], [gettingReady]),
    { ...before([gym]), starterGiven: true },
    { shared: "ready" },
    {
      shared: [
        {
          id: "a",
          name: "A",
          tasks: [{ id: "t", name: "T", minutes: 4 }, { id: "bad" }],
        },
        { id: "b", name: "B" },
        { id: 3, name: "C", tasks: [] },
      ],
      commitments: [
        {
          id: "a",
          name: "A",
          startMinutes: 600,
          endMinutes: 660,
          uses: [{ routineId: "a", leftOut: ["x", 1] }, { routineId: 2 }, "b"],
          tasks: [
            {
              id: "t",
              name: "T",
              minutes: 4,
              link: { routineId: "a", changed: ["items", "name", "colour"] },
            },
            { id: "u", name: "U", minutes: 4, link: { changed: [] } },
            { id: "v", name: "V", minutes: 4, link: "a" },
          ],
        },
      ],
    },
    { wake: { on: true, minutes: 420.0 } },
    { wake: { on: "yes", minutes: 7.5, days: null }, commitments: "gym" },
    { wake: { byDay: [420, "8", 7.5, null], style: "loud", vibrate: 0 }, paused: true },
    { wake: { byDay: "mon", style: "quiet", vibrate: false }, paused: "yes" },
    {
      commitments: [
        {
          id: "a",
          name: "A",
          startMinutes: 600,
          endMinutes: 660,
          tasks: [
            { id: "t", name: "T", minutes: 4 },
            { id: "u", name: "U", minutes: 2, items: ["Keys", 7, "Bar"] },
            { id: "v", name: "V", minutes: 2, items: "keys" },
            { id: "bad" },
          ],
        },
        { id: "b", name: "B", startMinutes: 1.5, endMinutes: 660 },
        { id: 3, name: "C", startMinutes: 600, endMinutes: 660 },
      ],
    },
    // Just once (ADR 0043): the trip and date are kept only where set.
    { commitments: [movie, { ...gym, tripMinutes: 0, skips: ["x"], wakeMinutes: 1 }] },
    { commitments: [{ ...movie, skips: "gym", wakeMinutes: "6", tripMinutes: 1.5 }] },
    { commitments: [{ ...movie, date: 20261216, skips: [7] }] },
    // Skipped days (ADR 0049): on what comes weekly only.
    {
      wake: { on: true, offDays: ["2026-12-15", 7] },
      commitments: [
        { ...gym, offDays: ["2026-12-16"] },
        { ...movie, offDays: ["2026-12-16"] },
      ],
    },
    { wake: { offDays: "2026-12-15" }, commitments: [{ ...gym, offDays: [] }] },
    // Another time on single days (ADR 0050).
    {
      wake: { on: true, dayTimes: { "2026-12-15": 540, "2026-12-16": 7.5 } },
      commitments: [
        { ...gym, dayTimes: { "2026-12-16": 600, "2026-12-18": "9" } },
        { ...movie, dayTimes: { "2026-12-16": 600 } },
      ],
    },
    { wake: { dayTimes: [540] }, commitments: [{ ...gym, dayTimes: {} }] },
  ];
  // The next Tuesday wake alarm and the next Wednesday gym are skipped.
  const skipping: Routines = {
    ...setUp,
    wake: { ...setUp.wake, offDays: ["2026-12-15"] },
    commitments: setUp.commitments.map((c, i) =>
      i === 0 ? { ...c, offDays: ["2026-12-16"] } : c,
    ),
  };
  const once = (change: Partial<Commitment>, more: Commitment[] = []): Routines => ({
    ...setUp,
    commitments: [...setUp.commitments, { ...movie, ...change }, ...more],
  });
  const tasks = gym.tasks; // 3, 5, 2, 5, 10 = 25
  const withTasks = (minutes: number[]): Commitment => ({
    ...gym,
    tasks: minutes.map((m, i) => ({
      id: `t${i}`,
      name: `Task ${i}`,
      minutes: m,
      items: [],
    })),
  });
  // The next Tuesday wake alarm is at 9:00, and the next Wednesday gym at 10:00.
  const moving: Routines = {
    ...setUp,
    wake: { ...setUp.wake, dayTimes: { "2026-12-15": 540 } },
    commitments: setUp.commitments.map((c, i) =>
      i === 0 ? { ...c, dayTimes: { "2026-12-16": 600 } } : c,
    ),
  };
  const gymAt = (dayTimes: Record<string, number>): Routines => ({
    ...setUp,
    commitments: [{ ...gym, dayTimes }],
  });
  const broken: [string, Routines][] = [
    ["a gym moved on no real day", gymAt({ "2026-02-30": 600 })],
    ["a gym moved so it rings before midnight", gymAt({ "2026-12-16": 20 })],
    ["a gym moved to the last minute", gymAt({ "2026-12-16": 24 * 60 - 1 })],
    [
      "a wake alarm moved past midnight",
      { ...setUp, wake: { ...setUp.wake, dayTimes: { "2026-12-16": 24 * 60 } } },
    ],
    [
      "a gym skipped on no real day",
      { ...setUp, commitments: [{ ...gym, offDays: ["2026-02-30"] }] },
    ],
    [
      "a wake alarm with fifteen skipped days",
      {
        ...setUp,
        wake: {
          ...setUp.wake,
          offDays: Array.from({ length: 15 }, () => "2026-12-15"),
        },
      },
    ],
    ["just once on no real day", once({ date: "2026-02-30" })],
    ["just once with weekdays too", once({ days: 4 })],
    ["a trip over four hours", once({ tripMinutes: 241 })],
    ["a trip that rings before midnight", once({ startMinutes: 30, endMinutes: 90 })],
    ["just once waking past midnight", once({ wakeMinutes: 24 * 60 })],
    ["just once skipping a bad id", once({ skips: ["has space"] })],
    ["wake past midnight", { ...setUp, wake: { ...setUp.wake, minutes: 24 * 60 } }],
    ["days out of range", { ...setUp, wake: { ...setUp.wake, days: 128 } }],
    [
      "start after end",
      { ...setUp, commitments: [{ ...gym, startMinutes: 600, endMinutes: 600 }] },
    ],
    ["empty name", { ...setUp, commitments: [{ ...gym, name: "  " }] }],
    ["long name", { ...setUp, commitments: [{ ...gym, name: "x".repeat(61) }] }],
    ["zero-minute task", { ...setUp, commitments: [withTasks([0])] }],
    ["2-hour-plus task", { ...setUp, commitments: [withTasks([121])] }],
    ["buffer over 60", { ...setUp, commitments: [{ ...gym, bufferMinutes: 61 }] }],
    [
      "rings before midnight",
      {
        ...setUp,
        commitments: [{ ...withTasks([60]), startMinutes: 30, endMinutes: 90 }],
      },
    ],
    ["same commitment id", { ...setUp, commitments: [gym, gym] }],
    [
      "same task id",
      { ...setUp, commitments: [{ ...gym, tasks: [tasks[0]!, tasks[0]!] }] },
    ],
    ["bad id", { ...setUp, commitments: [{ ...gym, id: "has space" }] }],
    [
      "nine items on a task",
      {
        ...setUp,
        commitments: [
          {
            ...gym,
            tasks: [
              { ...tasks[0]!, items: Array.from({ length: 9 }, (_, i) => `I${i}`) },
            ],
          },
        ],
      },
    ],
    [
      "blank item",
      {
        ...setUp,
        commitments: [{ ...gym, tasks: [{ ...tasks[0]!, items: ["Keys", " "] }] }],
      },
    ],
    [
      "day time past midnight",
      {
        ...setUp,
        wake: { ...setUp.wake, byDay: [24 * 60, null, null, null, null, null, null] },
      },
    ],
    ["same shared routine id", share([gym], [gettingReady, gettingReady])],
    ["blank shared routine name", share([gym], [{ ...gettingReady, name: " " }])],
    ["same step id in a routine", share([gym], steps(teeth, teeth))],
    ["zero-minute shared step", share([gym], steps({ ...teeth, minutes: 0 }))],
    ["a routine inside a routine", share([gym], steps(linked("teeth")))],
    [
      "eleven shared routines",
      share(
        [gym],
        Array.from({ length: 11 }, (_, i) => ({ ...gettingReady, id: `r${i}` })),
      ),
    ],
    ["using a routine that isn't there", share([using([bag])], [])],
    [
      "using a routine twice",
      share([{ ...using([bag]), uses: [...using([]).uses, ...using([]).uses] }]),
    ],
    [
      "a step linked to a routine not used here",
      share([{ ...gym, tasks: [linked("teeth")] }]),
    ],
  ];
  return {
    routinesFrom: sent.map((value) => ({ value, out: routinesFrom(value) })),
    ringMinutes: [
      gym,
      { ...gym, bufferMinutes: 0 },
      withTasks([]),
      withTasks([30, 30]),
      setUp.commitments[1]!,
      movie,
    ]
      // As they are read: with "Mental preparation" first.
      .map((c) => routinesFrom({ commitments: [c] }).commitments[0]!)
      .map((commitment) => ({ commitment, out: ringMinutes(commitment) })),
    taskRisks: [30, 25, 24, 22, 13, 10, 8, 3, 0, -5].map((minutesLeft) => ({
      tasks,
      minutesLeft,
      out: {
        risks: taskRisks(tasks, minutesLeft),
        pace: paceMinutes(minutesLeft, tasks),
      },
    })),
    validRoutines: [
      ["defaults", DEFAULT_ROUTINES] as [string, Routines],
      ["set up", setUp] as [string, Routines],
      ["just once", once({})] as [string, Routines],
      ["skipping the next ones", skipping] as [string, Routines],
      ["the next ones at another time", moving] as [string, Routines],
      ["a late gym that ends by midnight", gymAt({ "2026-12-16": 1420 })] as [
        string,
        Routines,
      ],
      ["sharing a routine", share([using(mixed)])] as [string, Routines],
      ...broken,
    ].map(([label, routines]) => ({ label, routines, out: validRoutines(routines) })),
    days: [
      ...[
        "2026-12-14",
        "2026-12-15",
        "2026-12-16",
        "2026-12-19",
        "2026-12-20",
        "2027-03-01",
      ].map((day): [Routines, DayKey] => [setUp, day]),
      // Just once: that day only, with the gym off and an earlier wake alarm (ADR 0043).
      [once({}), "2026-12-16"],
      [once({}), "2026-12-23"],
      [once({ on: false }), "2026-12-16"],
      [once({ date: "2026-12-20", skips: undefined }), "2026-12-20"],
      [once({}, [{ ...movie, id: "early", wakeMinutes: 300 }]), "2026-12-16"],
      // Skipped on one date, and back the week after (ADR 0049).
      ...["2026-12-15", "2026-12-16", "2026-12-22", "2026-12-23"].map(
        (day): [Routines, DayKey] => [skipping, day],
      ),
      // At another time on one date, and as usual the week after (ADR 0050).
      ...["2026-12-15", "2026-12-16", "2026-12-22", "2026-12-23"].map(
        (day): [Routines, DayKey] => [moving, day],
      ),
      // Something just once still wakes on a skipped day.
      [
        {
          ...once({ skips: undefined }),
          wake: { ...setUp.wake, offDays: ["2026-12-16"] },
        },
        "2026-12-16",
      ],
    ].map((row) => {
      const day = row[1] as DayKey;
      const routines = routinesFrom(row[0]);
      return {
        routines,
        day,
        out: {
          isoWeekday: isoWeekday(day),
          wakes: wakesOn(routines, day),
          wakeMinutes: wakeMinutesFor(routines, day),
          commitments: commitmentsOn(routines, day).map((c) => c.id),
          spans: commitmentsOn(routines, day).map((c) => [
            ringMinutes(c),
            c.startMinutes,
            c.endMinutes,
          ]),
          appliesOnGym: appliesOn(routines.commitments[0]!.days, isoWeekday(day)),
        },
      };
    }),
    syncShared: syncs.map(([label, routines]) => {
      const once = syncShared(routines);
      return { label, routines, out: { once, twice: syncShared(once) } };
    }),
    snoozeFor: [-1, 0, 1, 2, 3, 4, 9].map((ring) => ({ ring, out: snoozeFor(ring) })),
    rings: [false, true].flatMap((paused) =>
      ALERT_STYLES.map((style) => ({
        paused,
        style,
        out: rings({ ...setUp, paused }, style),
      })),
    ),
  };
}

function alertCases() {
  const custom: AlertSettings = {
    ...DEFAULT_ALERTS,
    nudgesOn: false,
    nudgeAfterMinutes: 240,
    softReminderMinutes: 300,
    stopAtMinutes: 22 * 60,
    notifications: { ...DEFAULT_ALERTS.notifications, bar: false, pinned: true },
    alarms: { ...DEFAULT_ALERTS.alarms, on: false },
  };
  const bases = [DEFAULT_ALERTS, custom];
  const sent: unknown[] = [
    null,
    {},
    [],
    DEFAULT_ALERTS,
    custom,
    { nudgesOn: false, nudgeAfterMinutes: 120, notifications: { bar: false } },
    { nudgesOn: "yes", nudgeAfterMinutes: 1.5, softReminderMinutes: 300.0, alarms: [] },
  ];
  type Op = { op: string; on: boolean; way?: "bar" | "popup" };
  const ops: Op[] = [true, false].flatMap((on) => [
    { op: "nudges", on },
    { op: "notifications", on },
    { op: "way", way: "bar", on },
    { op: "way", way: "popup", on },
    { op: "alarms", on },
  ]);
  const apply = (a: AlertSettings, o: Op) =>
    o.op === "nudges"
      ? setNudges(a, o.on)
      : o.op === "notifications"
        ? setNotifications(a, o.on)
        : o.op === "way"
          ? setNotificationWay(a, o.way!, o.on)
          : setAlarms(a, o.on);
  const timings = [120, 180, 240, 300].flatMap((nudgeAfterMinutes) =>
    [180, 240, 300, 360]
      .filter((soft) => soft > nudgeAfterMinutes)
      .map((softReminderMinutes) => ({
        ...DEFAULT_ALERTS,
        nudgeAfterMinutes,
        softReminderMinutes,
      })),
  );
  return {
    alertsFrom: sent.map((value) => ({ value, out: alertsFrom(value) })),
    switches: bases.flatMap((settings) =>
      ops.map((o) => {
        const out = apply(settings, o);
        return { settings, ...o, out, channels: effectiveChannels(out) };
      }),
    ),
    stepTiming: timings.flatMap((settings) =>
      (["nudgeAfter", "softReminder"] as const).flatMap((which) =>
        ([-1, 1] as const).map((delta) => {
          const b = stepTiming(settings, which, delta);
          return {
            settings,
            which,
            delta,
            out: {
              nudgeAfterMinutes: b.nudgeAfterMinutes,
              softReminderMinutes: b.softReminderMinutes,
              canStep: canStep(settings, which, delta),
            },
          };
        }),
      ),
    ),
    validTiming: [
      DEFAULT_ALERTS,
      custom,
      { ...DEFAULT_ALERTS, nudgeAfterMinutes: 60 },
      { ...DEFAULT_ALERTS, softReminderMinutes: 180 },
      { ...DEFAULT_ALERTS, softReminderMinutes: 420 },
      { ...DEFAULT_ALERTS, stopAtMinutes: 24 * 60 },
      { ...DEFAULT_ALERTS, snoozeMinutes: 4 },
      { ...DEFAULT_ALERTS, snoozeMinutes: 120 },
    ].map((settings) => ({ settings, out: validTiming(settings) })),
  };
}

/** Times of day on 2026-12-14 (and the night after) to ask the nudge plan at. */
const NUDGE_NOWS: Array<[number, number, number]> = [
  [7, 0, 0],
  [9, 30, 0],
  [13, 0, 0],
  [16, 10, 0],
  [21, 45, 0],
  [0, 30, 1],
];

function nudgeCases() {
  const zones = ["America/Toronto", "Asia/Kolkata", "Pacific/Auckland"];
  const timings = [
    undefined,
    nudgeTiming({
      ...DEFAULT_ALERTS,
      nudgeAfterMinutes: 120,
      softReminderMinutes: 180,
      stopAtMinutes: 22 * 60,
    }),
    nudgeTiming({ ...DEFAULT_ALERTS, stopAtMinutes: 60 }),
  ];
  const asked = zones.flatMap((tz) =>
    [[], ...DAYS_OF_LOGS].flatMap((logs) => {
      const entries = entriesFor(tz, logs);
      return NUDGE_NOWS.flatMap(([hour, minute, offset], nowIndex) => {
        const now = zonedTimeToUtc(
          { year: 2026, month: 12, day: 14 + offset, hour, minute },
          tz,
        );
        const seen = entries.filter((e) => e.startedAt <= now).reverse();
        return timings.flatMap((timing) =>
          [null, closedAt("2026-12-14", now - 1)].map((closed) => ({
            nowIndex,
            input: {
              day: "2026-12-14",
              entries: seen,
              closed,
              tz,
              cutoffMinutes: 300,
              now,
              ...(timing ? { timing } : {}),
            } satisfies NudgeInput,
          })),
        );
      });
    }),
  );
  // Days that start late (ADR 0053): the usual wake time, one at another time, one skipped, one woken
  // for something just once, and so late the nudge would pass midnight.
  const wake = { ...DEFAULT_ROUTINES.wake, on: true, minutes: 10 * 60 };
  const lateStarts: Routines["wake"][] = [
    wake,
    { ...wake, on: false },
    { ...wake, minutes: 9 * 60 },
    { ...wake, minutes: 9 * 60 + 1 },
    { ...wake, minutes: 12 * 60 },
    { ...wake, minutes: 23 * 60 + 50 },
    { ...wake, byDay: [null, 11 * 60, null, null, null, null, null] },
    { ...wake, dayTimes: { "2026-12-14": 7 * 60 } },
    { ...wake, offDays: ["2026-12-14"] },
  ];
  const lateDays = [
    ...lateStarts.map((w): Routines => ({ ...DEFAULT_ROUTINES, wake: w })),
    {
      ...DEFAULT_ROUTINES,
      wake,
      commitments: [
        {
          ...DEFAULT_ROUTINES.commitments[0]!,
          days: 0,
          date: "2026-12-14",
          wakeMinutes: 6 * 60,
        },
      ],
    },
  ].map((routines) => ({
    nowIndex: 0,
    input: {
      day: "2026-12-14",
      entries: [],
      closed: null,
      tz: "America/Toronto",
      cutoffMinutes: 300,
      now: zonedTimeToUtc(
        { year: 2026, month: 12, day: 14, hour: 7, minute: 0 },
        "America/Toronto",
      ),
      routines,
    } satisfies NudgeInput,
  }));
  const all = [...asked, ...lateDays];
  // The nudge lists are long, so each names its input by its place in planNudges (`case`), and
  // only open days at three of the times are listed.
  const LISTED_NOWS = [0, 3, 4];
  return {
    planNudges: all.map(({ input }) => ({ input, out: planNudges(input) })),
    nudgeMessage: all.flatMap(({ input, nowIndex }, index) =>
      input.closed === null && LISTED_NOWS.includes(nowIndex)
        ? [false, true].map((wholeDay) => ({
            case: index,
            wholeDay,
            out: nudgeMessage(input, wholeDay),
          }))
        : [],
    ),
  };
}

function closedAt(day: string, at: number): ClosedDay {
  return { userId: "u", day, closedAt: at, closedBy: "bed" };
}

/** The file's text: one case per line, so a rule change shows up as a diff of the cases it moved. */
export function coreCasesJson(): string {
  const areas = Object.entries(buildCoreCases()).map(([area, groups]) => {
    const lists = Object.entries(groups).map(
      ([name, cases]) =>
        `  ${JSON.stringify(name)}: [\n${(cases as unknown[])
          .map((c) => `   ${JSON.stringify(c)}`)
          .join(",\n")}\n  ]`,
    );
    return ` ${JSON.stringify(area)}: {\n${lists.join(",\n")}\n }`;
  });
  return `{\n${areas.join(",\n")}\n}\n`;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  writeFileSync(CORE_CASES_PATH, coreCasesJson());
  console.log(`Wrote ${CORE_CASES_PATH}`);
}
