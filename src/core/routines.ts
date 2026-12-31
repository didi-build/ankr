// The wake alarm and time commitments (ADR 0031): what is set up in Settings › My rhythm, the
// rules that turn it into alarm times, and what one morning's run records. Saved on the server
// (`PUT /api/routines`, `PUT /api/runs/{id}`) and on the phone first; the Flutter app's Dart port
// gives the same answers (test/fixtures/core-cases.json, area `routines`).
//
// A commitment is something at a fixed time (the gym at 8:30). It has get-ready tasks with rough
// minutes, and its alarm rings early enough to do them all, and the trip there: start − tasks −
// buffer − trip. The wake alarm is separate and only gets you up. A commitment is weekly, or just
// once, on its `date` (ADR 0043).
//
// Days are a 7-bit mask, bit 0 = Monday … bit 6 = Sunday (ISO weekday − 1). Times of day are
// minutes after local midnight.
//
// Pure: no I/O.

import type { DayKey } from "./local-time.ts";

export interface RoutineTask {
  /** Made on the phone; stays when the task is renamed, so history can follow it. */
  id: string;
  name: string;
  /** Rough minutes it takes ("~5 min"). */
  minutes: number;
  /**
   * Small things that go with it, too quick for a line of their own ("Grab a protein bar"):
   * shown under the task while it's current, ticked there one by one (ADR 0035), with no time.
   */
  items: string[];
  /** Set when the step came from a shared routine (ADR 0033); absent on a commitment's own. */
  link?: TaskLink;
}

/** What a commitment can word differently from the shared step, just for itself. */
export type TaskField = "name" | "minutes" | "items";
export const TASK_FIELDS: readonly TaskField[] = ["name", "minutes", "items"];

/**
 * Ties a commitment's task to a shared routine's step with the same id. The task keeps a full copy
 * of the step, so the alarm and the checklist read one plain list; `syncShared` refreshes the copy.
 */
export interface TaskLink {
  routineId: string;
  /** The fields this commitment set for itself, which the shared step no longer changes. */
  changed: TaskField[];
}

/** A routine set up once and used by several commitments ("Getting ready", ADR 0033). */
export interface SharedRoutine {
  id: string;
  name: string;
  /** Its steps in their usual order; never linked themselves. */
  tasks: RoutineTask[];
}

/** A commitment's use of a shared routine. */
export interface RoutineUse {
  routineId: string;
  /** Ids of the steps taken off here, so they don't come back. */
  leftOut: string[];
}

export interface Commitment {
  id: string;
  name: string;
  /** When it starts and ends, minutes after midnight. */
  startMinutes: number;
  endMinutes: number;
  /** The days it applies to (bit 0 = Monday). */
  days: number;
  /** Spare minutes on top of the tasks. */
  bufferMinutes: number;
  on: boolean;
  /** In the order they are done. */
  tasks: RoutineTask[];
  /** The shared routines among its tasks (ADR 0033). */
  uses: RoutineUse[];
  /** How its alarm reaches you (ADR 0032). */
  style: AlertStyle;
  vibrate: boolean;
  /** Minutes it takes to get there, if any (ADR 0043). */
  tripMinutes?: number;
  /**
   * Just once, on this day (ADR 0043). Its `days` are none, so an app from before this never rings
   * it weekly.
   */
  date?: DayKey;
  /** With a `date`: the weekly commitments (ids) that are off that day because of it. */
  skips?: string[];
  /** With a `date`: when to wake up that day because of it, minutes after midnight. */
  wakeMinutes?: number;
  /** On a weekly one: the days it is skipped, just those (ADR 0049). */
  offDays?: DayKey[];
  /** On a weekly one: the days it starts at another time, just those (ADR 0050). */
  dayTimes?: DayTimes;
}

/** A time of its own for single dates, minutes after midnight. */
export type DayTimes = Record<DayKey, number>;

/**
 * How a stop on the day reaches you (ADR 0032): an alarm (full screen or banner, rings until
 * answered), a notification (a card in the bar, the sound once), or quiet (shows on Today only,
 * nothing rings).
 */
export type AlertStyle = "alarm" | "notification" | "quiet";
export const ALERT_STYLES: readonly AlertStyle[] = ["alarm", "notification", "quiet"];

export interface WakeAlarm {
  on: boolean;
  /** The usual time, minutes after midnight. */
  minutes: number;
  days: number;
  /**
   * A time of its own for a weekday, Monday first (7 entries); null = the usual time. A day
   * strip in My rhythm sets them (ADR 0032).
   */
  byDay: (number | null)[];
  style: AlertStyle;
  vibrate: boolean;
  /** The days it is skipped, just those (ADR 0049). */
  offDays?: DayKey[];
  /** The days it rings at another time, just those, each a minute of the day (ADR 0050). */
  dayTimes?: DayTimes;
}

/** What Settings › My rhythm saves for the wake alarm and the commitments. */
export interface Routines {
  wake: WakeAlarm;
  commitments: Commitment[];
  /** Routines several commitments share (ADR 0033). */
  shared: SharedRoutine[];
  /**
   * The starter routine has been handed over (ADR 0036), so deleting it is for good. False on
   * settings saved before it existed; reading those adds it (`withStarter`).
   */
  starterGiven: boolean;
  /** "Pause all alerts": nothing rings (wake, commitments, food), the plan stays (ADR 0032). */
  paused: boolean;
}

/** No weekday with a time of its own. */
export const USUAL_EVERY_DAY: (number | null)[] = [
  null,
  null,
  null,
  null,
  null,
  null,
  null,
];

export const EVERY_DAY = 0b1111111;

/** The step every get-ready list opens with, "Mental preparation" (ADR 0054). */
export const PREP_ID = "prep";
const FIRST_PREP_MINUTES = 5;
const prepTask = (minutes: number): RoutineTask => ({
  id: PREP_ID,
  name: "Mental preparation",
  minutes,
  items: [],
});

/** The starter routine, "Getting ready" (ADR 0036). */
export const STARTER_ID = "getting-ready";
const STARTER: SharedRoutine = {
  id: STARTER_ID,
  name: "Getting ready",
  tasks: [
    { id: "teeth", name: "Brush my teeth", minutes: 3, items: [] },
    { id: "clothes", name: "Put on clothes", minutes: 5, items: [] },
  ],
};
/** The starter gym's own words for "Put on clothes". */
const GYM_CLOTHES = "Put on gym clothes";

/**
 * Before anything is set up: no alarm rings. The gym is there with the prototype's tasks, two of
 * them from the starter routine, so Settings shows how the pieces fit, but on no days until
 * they're picked.
 */
export const DEFAULT_ROUTINES: Routines = {
  wake: {
    on: false,
    minutes: 7 * 60 + 45,
    days: EVERY_DAY,
    byDay: USUAL_EVERY_DAY,
    style: "alarm",
    vibrate: true,
  },
  paused: false,
  commitments: [
    {
      id: "gym",
      name: "Gym",
      startMinutes: 8 * 60 + 30,
      endMinutes: 9 * 60 + 30,
      days: 0,
      bufferMinutes: 5,
      on: true,
      tasks: [
        prepTask(FIRST_PREP_MINUTES),
        { ...STARTER.tasks[0]!, link: { routineId: STARTER_ID, changed: [] } },
        {
          ...STARTER.tasks[1]!,
          name: GYM_CLOTHES,
          link: { routineId: STARTER_ID, changed: ["name"] },
        },
        { id: "water", name: "Fill my water bottle", minutes: 2, items: [] },
        { id: "bag", name: "Pack my gym bag", minutes: 5, items: [] },
        { id: "out", name: "Head out to the gym", minutes: 10, items: [] },
      ],
      uses: [{ routineId: STARTER_ID, leftOut: [] }],
      style: "alarm",
      vibrate: true,
    },
  ],
  shared: [STARTER],
  starterGiven: true,
};

/** How long getting into it takes on a list that hasn't said: as on the first that has. */
export function prepMinutes(r: Routines): number {
  for (const c of r.commitments) {
    const prep = c.tasks.find((t) => t.id === PREP_ID);
    if (prep) return prep.minutes;
  }
  return FIRST_PREP_MINUTES;
}

/**
 * A list with its "Mental preparation" first: its own one, or a new one of `minutes`. A list with
 * nothing else on it has none, and a full one gets none.
 */
export function withPrep(tasks: RoutineTask[], minutes: number): RoutineTask[] {
  const steps = tasks.filter((t) => t.id !== PREP_ID);
  if (steps.length === 0) return [];
  const prep = tasks.find((t) => t.id === PREP_ID);
  if (!prep && steps.length >= LIMITS.tasks) return tasks;
  return [prep ?? prepTask(minutes), ...steps];
}

/** `withPrep` on every commitment, except where the alarm would then ring the day before. */
function withPreps(r: Routines): Routines {
  const minutes = prepMinutes(r);
  return {
    ...r,
    commitments: r.commitments.map((c) => {
      const prepared = { ...c, tasks: withPrep(c.tasks, minutes) };
      const days = [
        prepared,
        ...Object.keys(c.dayTimes ?? {}).map((d) => onDay(prepared, d)),
      ];
      return c.tasks.some((t) => t.id === PREP_ID) ||
        days.every((d) => ringMinutes(d) >= 0)
        ? prepared
        : c;
    }),
  };
}

/** Snooze lengths, one per ring: shorter each time, then no Snooze. */
export const SNOOZE_LADDER = [9, 7, 5, 3] as const;
/** "Still up?" asks this long after the wake alarm stops. */
export const STILL_UP_AFTER_MINUTES = 5;
/** With no answer this long, the wake alarm rings again (without Snooze). */
export const STILL_UP_WAIT_MINUTES = 2;

/** Limits Settings keeps to. */
export const LIMITS = {
  nameLength: 60,
  taskMinutes: [1, 120] as const,
  bufferMinutes: [0, 60] as const,
  tripMinutes: [0, 240] as const,
  commitments: 10,
  shared: 10,
  tasks: 20,
  taskItems: 8,
  offDays: 14,
};

/** The snooze offered at ring `ring` (0 = the first ring); null once the ladder runs out. */
export function snoozeFor(ring: number): number | null {
  return Number.isInteger(ring) && ring >= 0 && ring < SNOOZE_LADDER.length
    ? SNOOZE_LADDER[ring]!
    : null;
}

/** Whether a days mask includes an ISO weekday (1 = Monday … 7 = Sunday). */
export function appliesOn(days: number, isoWeekday: number): boolean {
  return (days & (1 << (isoWeekday - 1))) !== 0;
}

/** The ISO weekday (1 = Monday … 7 = Sunday) of a day key. */
export function isoWeekday(day: DayKey): number {
  const [y, m, d] = day.split("-").map(Number);
  const sunday0 = new Date(Date.UTC(y!, m! - 1, d!)).getUTCDay();
  return sunday0 === 0 ? 7 : sunday0;
}

export const taskMinutes = (tasks: readonly { minutes: number }[]): number =>
  tasks.reduce((sum, t) => sum + t.minutes, 0);

/** When to head out: its start, less the trip, less the buffer. */
export function leaveMinutes(c: Commitment): number {
  return c.startMinutes - (c.tripMinutes ?? 0) - c.bufferMinutes;
}

/** When the commitment's alarm rings: every task before it is time to head out. */
export function ringMinutes(c: Commitment): number {
  return leaveMinutes(c) - taskMinutes(c.tasks);
}

/**
 * Ahead (positive) or behind (negative): minutes until the commitment, less the open tasks.
 * "5 min ahead" means five spare minutes if every open task takes its rough time.
 */
export function paceMinutes(
  minutesLeft: number,
  openTasks: readonly { minutes: number }[],
): number {
  return minutesLeft - taskMinutes(openTasks);
}

/**
 * Brings every commitment's copies in line with the shared routines, whenever settings are saved:
 *
 * - a linked task takes its step's name, minutes and items, except those changed just there;
 * - a step new to the routine joins each commitment using it, after the step before it (else before
 *   the one after it), unless it was left out there; a routine just added goes first, in its order;
 * - a step gone from the routine leaves the commitments too;
 * - a routine that is gone leaves its steps behind as the commitment's own.
 *
 * A commitment's own task that already has a step's id stays, and the step isn't added again.
 * The order of a commitment's tasks is its own and is never changed, but for "Mental preparation",
 * which is always first (ADR 0054). Running it twice changes
 * nothing more.
 */
export function syncShared(r: Routines): Routines {
  const routines = new Map(r.shared.map((x) => [x.id, x]));
  return withPreps({
    ...r,
    commitments: r.commitments.map((c) => syncCommitment(c, routines)),
  });
}

function syncCommitment(
  c: Commitment,
  routines: ReadonlyMap<string, SharedRoutine>,
): Commitment {
  const uses = c.uses
    .filter((u) => routines.has(u.routineId))
    .map((u) => {
      const steps = routines.get(u.routineId)!.tasks;
      return {
        ...u,
        leftOut: u.leftOut.filter((id) => steps.some((t) => t.id === id)),
      };
    });
  let tasks = c.tasks.flatMap((t): RoutineTask[] => {
    if (!t.link) return [t];
    const { routineId, changed } = t.link;
    if (!uses.some((u) => u.routineId === routineId)) {
      return [{ id: t.id, name: t.name, minutes: t.minutes, items: t.items }];
    }
    const step = routines.get(routineId)!.tasks.find((s) => s.id === t.id);
    if (!step) return [];
    return [
      {
        ...t,
        name: changed.includes("name") ? t.name : step.name,
        minutes: changed.includes("minutes") ? t.minutes : step.minutes,
        items: changed.includes("items") ? t.items : step.items,
      },
    ];
  });
  for (const use of uses)
    tasks = withNewSteps(tasks, use, routines.get(use.routineId)!);
  return { ...c, tasks, uses };
}

/** The tasks with the routine's steps that are neither there yet nor left out. */
function withNewSteps(
  tasks: RoutineTask[],
  use: RoutineUse,
  routine: SharedRoutine,
): RoutineTask[] {
  const out = [...tasks];
  const steps = routine.tasks;
  const at = (id: string) => out.findIndex((t) => t.id === id);
  // Where a routine with none of its steps here yet starts: the top.
  let place = 0;
  steps.forEach((step, i) => {
    const here = at(step.id);
    if (here >= 0) {
      place = here + 1;
      return;
    }
    if (use.leftOut.includes(step.id)) return;
    if (!steps.slice(0, i).some((s) => at(s.id) >= 0)) {
      const after = steps.slice(i + 1).find((s) => at(s.id) >= 0);
      place = after ? at(after.id) : 0;
    }
    out.splice(place, 0, {
      ...step,
      link: { routineId: routine.id, changed: [] },
    });
    place += 1;
  });
  return out;
}

/**
 * Hands settings from before the starter routine theirs, once (ADR 0036). It is made from the
 * gym's own teeth and clothes steps, as they are named and timed there, and those now follow it:
 * no task is added, moved, reworded or retimed, so every alarm stays put. Without those steps it
 * is there to look at, used by nothing. Anyone who has made a routine already gets none.
 */
export function withStarter(r: Routines): Routines {
  if (r.starterGiven) return r;
  const given = { ...r, starterGiven: true };
  if (r.shared.length > 0) return given;
  const isStep = (t: RoutineTask) =>
    !t.link && STARTER.tasks.some((step) => step.id === t.id);
  const gym = r.commitments.find((c) => c.id === "gym");
  const steps = gym?.tasks.filter(isStep) ?? [];
  if (!gym || steps.length === 0) return { ...given, shared: [STARTER] };
  const usual = (t: RoutineTask) =>
    t.name === GYM_CLOTHES ? "Put on clothes" : t.name;
  const linked: Commitment = {
    ...gym,
    uses: [...gym.uses, { routineId: STARTER_ID, leftOut: [] }],
    tasks: gym.tasks.map((t) =>
      isStep(t)
        ? {
            ...t,
            link: {
              routineId: STARTER_ID,
              changed: usual(t) === t.name ? [] : ["name"],
            },
          }
        : t,
    ),
  };
  return {
    ...given,
    commitments: r.commitments.map((c) => (c === gym ? linked : c)),
    shared: [{ ...STARTER, tasks: steps.map((t) => ({ ...t, name: usual(t) })) }],
  };
}

/** How an open task looks against the time left. */
export type TaskRisk = "fits" | "wontFinish" | "wontReach";

/**
 * Each open task, in order, against the minutes left: it fits; you'd start it but not finish it
 * (olive-gold); or you'd never reach it (red). A task that ends exactly on time fits.
 */
export function taskRisks(
  openTasks: readonly { minutes: number }[],
  minutesLeft: number,
): TaskRisk[] {
  let start = 0;
  return openTasks.map((t) => {
    const end = start + t.minutes;
    const risk: TaskRisk =
      end <= minutesLeft ? "fits" : start < minutesLeft ? "wontFinish" : "wontReach";
    start = end;
    return risk;
  });
}

/** The commitments set for just this day. */
export function onceOn(r: Routines, day: DayKey): Commitment[] {
  return r.commitments.filter((c) => c.on && c.date === day);
}

/** Whether a weekly commitment is off on this one day: skipped, or for something set just once. */
export function skippedOn(r: Routines, c: Commitment, day: DayKey): boolean {
  return (
    (c.offDays ?? []).includes(day) ||
    onceOn(r, day).some((once) => once.skips?.includes(c.id))
  );
}

/** A commitment as it is on one day: at that day's own time, as long as usual (ADR 0050). */
export function onDay(c: Commitment, day: DayKey): Commitment {
  const start = c.dayTimes?.[day];
  if (start === undefined) return c;
  const end = Math.min(start + c.endMinutes - c.startMinutes, 24 * 60 - 1);
  return { ...c, startMinutes: start, endMinutes: end };
}

/** The commitments that ring on a day, as they are that day, by ring time. */
export function commitmentsOn(r: Routines, day: DayKey): Commitment[] {
  const weekday = isoWeekday(day);
  return r.commitments
    .filter(
      (c) =>
        c.on &&
        (c.date === undefined
          ? appliesOn(c.days, weekday) && !skippedOn(r, c, day)
          : c.date === day),
    )
    .map((c) => onDay(c, day))
    .sort((a, b) => ringMinutes(a) - ringMinutes(b));
}

/** The wake time that something set just once gives this day; null without one. */
export function onceWakeMinutes(r: Routines, day: DayKey): number | null {
  const times = onceOn(r, day).flatMap((c) => c.wakeMinutes ?? []);
  return times.length === 0 ? null : Math.min(...times);
}

/**
 * Whether the wake alarm is set for a day (it shows on Today even when quiet or paused). A day it
 * is skipped still wakes for something set just once that asked for it.
 */
export function wakesOn(r: Routines, day: DayKey): boolean {
  return (
    onceWakeMinutes(r, day) !== null ||
    (r.wake.on &&
      appliesOn(r.wake.days, isoWeekday(day)) &&
      !(r.wake.offDays ?? []).includes(day))
  );
}

/**
 * The wake time on a day: the one something set just once asks for, else the one given to just that
 * day, else its weekday's.
 */
export function wakeMinutesFor(r: Routines, day: DayKey): number {
  return (
    onceWakeMinutes(r, day) ??
    r.wake.dayTimes?.[day] ??
    wakeMinutesOn(r.wake, isoWeekday(day))
  );
}

/** The wake time on an ISO weekday (1 = Monday): that day's own time, else the usual one. */
export function wakeMinutesOn(wake: WakeAlarm, isoWeekdayNumber: number): number {
  return wake.byDay[isoWeekdayNumber - 1] ?? wake.minutes;
}

/** Whether a stop with this style makes a sound: everything but quiet, and nothing while paused. */
export function rings(r: Routines, style: AlertStyle): boolean {
  return !r.paused && style !== "quiet";
}

/**
 * Whether the settings make sense: whole minutes within the day, a start before the end, names of
 * 1 to 60 characters, tasks of 1 to 120 minutes with up to 8 small items (named like a task), a
 * buffer of 0 to 60, a trip of 0 to 240, unique ids, shared routines that exist where they're used,
 * and an alarm that rings on the same day (not before midnight). One set just once has a real date
 * and no weekdays, and only such a one can change that day's gym or wake time. Only what comes
 * weekly has skipped days or days at another time, up to 14 real ones of each, and it still rings
 * on that same day.
 */
export function validRoutines(r: Routines): boolean {
  const minuteOfDay = (n: number) => Number.isInteger(n) && n >= 0 && n < 24 * 60;
  const mask = (n: number) => Number.isInteger(n) && n >= 0 && n <= EVERY_DAY;
  const name = (s: string) => s.trim().length > 0 && s.length <= LIMITS.nameLength;
  const id = (s: string) => /^[A-Za-z0-9_-]{1,64}$/.test(s);
  const between = (n: number, [lo, hi]: readonly [number, number]) =>
    Number.isInteger(n) && n >= lo && n <= hi;
  const unique = (ids: string[]) => new Set(ids).size === ids.length;
  const offDays = (days: DayKey[] = []) =>
    days.length <= LIMITS.offDays && days.every(isDayKey);
  if (!minuteOfDay(r.wake.minutes) || !mask(r.wake.days)) return false;
  const dayTimes = (times: DayTimes = {}) =>
    Object.keys(times).length <= LIMITS.offDays &&
    Object.entries(times).every(([day, m]) => isDayKey(day) && minuteOfDay(m));
  if (!offDays(r.wake.offDays) || !dayTimes(r.wake.dayTimes)) return false;
  if (r.wake.byDay.length !== 7) return false;
  if (!r.wake.byDay.every((m) => m === null || minuteOfDay(m))) return false;
  const styles = [r.wake.style, ...r.commitments.map((c) => c.style)];
  if (!styles.every((x) => ALERT_STYLES.includes(x))) return false;
  if (r.commitments.length > LIMITS.commitments) return false;
  if (!unique(r.commitments.map((c) => c.id))) return false;
  const validTasks = (tasks: RoutineTask[]) =>
    tasks.length <= LIMITS.tasks &&
    unique(tasks.map((t) => t.id)) &&
    tasks.every(
      (t) =>
        id(t.id) &&
        name(t.name) &&
        between(t.minutes, LIMITS.taskMinutes) &&
        t.items.length <= LIMITS.taskItems &&
        t.items.every(name),
    );
  if (r.shared.length > LIMITS.shared || !unique(r.shared.map((x) => x.id)))
    return false;
  if (
    !r.shared.every(
      (x) =>
        id(x.id) &&
        name(x.name) &&
        validTasks(x.tasks) &&
        x.tasks.every((t) => !t.link),
    )
  )
    return false;
  const shared = new Set(r.shared.map((x) => x.id));
  return r.commitments.every(
    (c) =>
      id(c.id) &&
      name(c.name) &&
      minuteOfDay(c.startMinutes) &&
      minuteOfDay(c.endMinutes) &&
      c.startMinutes < c.endMinutes &&
      mask(c.days) &&
      between(c.bufferMinutes, LIMITS.bufferMinutes) &&
      between(c.tripMinutes ?? 0, LIMITS.tripMinutes) &&
      (c.date === undefined
        ? c.skips === undefined &&
          c.wakeMinutes === undefined &&
          offDays(c.offDays) &&
          dayTimes(c.dayTimes) &&
          Object.keys(c.dayTimes ?? {}).every((day) => {
            const there = onDay(c, day);
            return there.startMinutes < there.endMinutes && ringMinutes(there) >= 0;
          })
        : isDayKey(c.date) &&
          c.days === 0 &&
          c.offDays === undefined &&
          c.dayTimes === undefined &&
          (c.skips ?? []).length <= LIMITS.commitments &&
          (c.skips ?? []).every(id) &&
          minuteOfDay(c.wakeMinutes ?? 0)) &&
      validTasks(c.tasks) &&
      unique(c.uses.map((u) => u.routineId)) &&
      c.uses.every((u) => shared.has(u.routineId)) &&
      c.tasks.every(
        (t) => !t.link || c.uses.some((u) => u.routineId === t.link!.routineId),
      ) &&
      ringMinutes(c) >= 0,
  );
}

/** A real calendar day, "2026-12-25". */
function isDayKey(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const [y, m, d] = value.split("-").map(Number);
  const at = new Date(Date.UTC(y!, m! - 1, d!));
  return at.getUTCMonth() === m! - 1 && at.getUTCDate() === d!;
}

/**
 * Reads a saved value, field by field: anything missing or of the wrong kind takes the default,
 * so a newer field never breaks an older row. A commitment or task that can't be read is dropped.
 * Settings from before the starter routine get it here (`withStarter`).
 */
export function routinesFrom(value: unknown): Routines {
  const v = isObject(value) ? value : {};
  const w = isObject(v.wake) ? v.wake : {};
  const d = DEFAULT_ROUTINES;
  // Never set up: the starter gym, and the routine it uses.
  const setUp = Array.isArray(v.commitments);
  const read = withStarter({
    wake: {
      on: bool(w.on, d.wake.on),
      minutes: int(w.minutes, d.wake.minutes),
      days: int(w.days, d.wake.days),
      byDay: byDayFrom(w.byDay),
      style: styleFrom(w.style),
      vibrate: bool(w.vibrate, true),
      ...changedDaysFrom(w),
    },
    paused: bool(v.paused, false),
    commitments: Array.isArray(v.commitments)
      ? v.commitments.flatMap((c) => {
          const parsed = commitmentFrom(c);
          return parsed ? [parsed] : [];
        })
      : d.commitments,
    shared: setUp ? listOf(v.shared, sharedFrom) : d.shared,
    starterGiven: !setUp || bool(v.starterGiven, false),
  });
  return withPreps(read);
}

/** Each entry of a list that can be read; anything but a list is none. */
function listOf<T>(value: unknown, read: (x: unknown) => T | null): T[] {
  return Array.isArray(value)
    ? value.flatMap((x) => {
        const parsed = read(x);
        return parsed === null ? [] : [parsed];
      })
    : [];
}

function sharedFrom(value: unknown): SharedRoutine | null {
  if (
    !isObject(value) ||
    typeof value.id !== "string" ||
    typeof value.name !== "string"
  ) {
    return null;
  }
  return { id: value.id, name: value.name, tasks: listOf(value.tasks, taskFrom) };
}

function useFrom(value: unknown): RoutineUse | null {
  if (!isObject(value) || typeof value.routineId !== "string") return null;
  return { routineId: value.routineId, leftOut: itemsFrom(value.leftOut) };
}

function taskFrom(value: unknown): RoutineTask | null {
  if (
    !isObject(value) ||
    typeof value.id !== "string" ||
    typeof value.name !== "string" ||
    !isInt(value.minutes)
  ) {
    return null;
  }
  const link = linkFrom(value.link);
  return {
    id: value.id,
    name: value.name,
    minutes: value.minutes,
    items: itemsFrom(value.items),
    ...(link && { link }),
  };
}

function linkFrom(value: unknown): TaskLink | null {
  if (!isObject(value) || typeof value.routineId !== "string") return null;
  const changed = itemsFrom(value.changed);
  return {
    routineId: value.routineId,
    changed: TASK_FIELDS.filter((f) => changed.includes(f)),
  };
}

function commitmentFrom(value: unknown): Commitment | null {
  if (
    !isObject(value) ||
    typeof value.id !== "string" ||
    typeof value.name !== "string"
  ) {
    return null;
  }
  const start = value.startMinutes,
    end = value.endMinutes;
  if (!isInt(start) || !isInt(end)) return null;
  return {
    id: value.id,
    name: value.name,
    startMinutes: start,
    endMinutes: end,
    days: int(value.days, 0),
    bufferMinutes: int(value.bufferMinutes, 0),
    on: bool(value.on, true),
    tasks: listOf(value.tasks, taskFrom),
    uses: listOf(value.uses, useFrom),
    style: styleFrom(value.style),
    vibrate: bool(value.vibrate, true),
    ...dayFieldsFrom(value),
  };
}

/** The days skipped (ADR 0049) and at another time (ADR 0050), only where there are any. */
function changedDaysFrom(
  value: Record<string, unknown>,
): Pick<WakeAlarm, "offDays" | "dayTimes"> {
  const offDays = itemsFrom(value.offDays);
  const times = Object.entries(isObject(value.dayTimes) ? value.dayTimes : {}).filter(
    (entry): entry is [DayKey, number] => isInt(entry[1]),
  );
  return {
    ...(offDays.length > 0 && { offDays }),
    ...(times.length > 0 && { dayTimes: Object.fromEntries(times) }),
  };
}

/**
 * A commitment's trip and date (ADR 0043) or changed days (ADR 0049, 0050), only where set; none of
 * them on one from before.
 */
function dayFieldsFrom(
  value: Record<string, unknown>,
): Pick<
  Commitment,
  "tripMinutes" | "date" | "skips" | "wakeMinutes" | "offDays" | "dayTimes"
> {
  const { tripMinutes: trip, date, wakeMinutes: wake } = value;
  const skips = itemsFrom(value.skips);
  return {
    ...(isInt(trip) && trip !== 0 && { tripMinutes: trip }),
    ...(typeof date === "string"
      ? {
          date,
          ...(skips.length > 0 && { skips }),
          ...(isInt(wake) && { wakeMinutes: wake }),
        }
      : changedDaysFrom(value)),
  };
}

/** The strings of a list (a task's small items, ids); anything else is none. */
function itemsFrom(value: unknown): string[] {
  return Array.isArray(value)
    ? value.filter((x): x is string => typeof x === "string")
    : [];
}

/** Seven weekday times, each a whole minute or null; anything else is the usual time. */
function byDayFrom(value: unknown): (number | null)[] {
  const list = Array.isArray(value) ? value : [];
  return USUAL_EVERY_DAY.map((_, i) => (isInt(list[i]) ? (list[i] as number) : null));
}

function styleFrom(value: unknown): AlertStyle {
  return ALERT_STYLES.includes(value as AlertStyle) ? (value as AlertStyle) : "alarm";
}

// --- Runs: what one morning records -----------------------------------------------------------

/** How a get-ready task ended up. "later" = ticked after the run, later that day. */
export type TaskStatus = "done" | "skipped" | "later";

export interface TaskEvent {
  taskId: string;
  /** Copied, so history stays right after a rename or removal. */
  name: string;
  plannedMinutes: number;
  status: TaskStatus;
  /** When it became current (UTC ms); null if it never did. */
  startedAt: number | null;
  /** When it was done or skipped. */
  at: number;
}

export interface WakeRun {
  kind: "wake";
  rangAt: number;
  snoozes: number;
  /** When the sun was slid up. */
  upAt: number | null;
  /** When "Still up?" was answered. */
  stillUpAt: number | null;
  /** Whether no answer brought the alarm back. */
  rangAgain: boolean;
}

/** The commitment as it was planned when its alarm rang. */
export interface RunPlan {
  name: string;
  /** The start that day (UTC ms). */
  startAt: number;
  tasks: { id: string; name: string; minutes: number }[];
  /** When to head out (UTC ms), if it had a trip (ADR 0043). */
  leaveAt?: number;
  /** It was set for just that day (ADR 0043). */
  oneTime?: boolean;
}

/** What a run started by hand is for: a commitment, a shared routine alone, or just a name. */
export type OnceOf = "commitment" | "routine" | "other";

/** What a routine started right away is for (ADR 0044): being ready by a time, or being there. */
export type ReadyAim = "ready" | "there";

/**
 * On a run that didn't come from the week's plan (ADR 0042): the gym at another time, getting ready
 * with no gym after it, a walk.
 */
export interface OnceRun {
  of: OnceOf;
  /** Whether it was given a time. Without one, nothing on it is early or late. */
  timed: boolean;
  /** When its list closes by itself (UTC ms). */
  endAt: number;
  /** On a routine started against a time, which is the plan's `startAt` (ADR 0044). */
  aim?: ReadyAim;
}

export interface CommitmentRun {
  kind: "commitment";
  /** The commitment's id; on a `once` run also a shared routine's, or one of its own. */
  commitmentId: string;
  rangAt: number;
  /** Minutes pushed back with "In 5 min". */
  snoozedMinutes: number;
  /** When the checklist was started. */
  startedAt: number | null;
  /**
   * When the list was over (ADR 0046): "Head out" with a trip (the plan's `leaveAt`), else its last
   * step. Before that ADR only "Head out", with `arrivedAt` after it.
   */
  leftAt?: number;
  /**
   * "I'm ready", a routine on its own done, or logged by hand. On runs from before ADR 0046 also
   * "I'm at the gym", which nobody is asked any more.
   */
  arrivedAt: number | null;
  /** "Not today". */
  skipped: boolean;
  tasks: TaskEvent[];
  /**
   * Kept so a later change in My rhythm (a new gym time, another task) leaves this day as it
   * was. Missing on runs from before 2026-12-22.
   */
  plan?: RunPlan;
  /** Only on a run started or planned by hand. Until it rings, `rangAt` is 0. */
  once?: OnceRun;
}

/**
 * What stays of a run the user deleted (ADR 0040): that it was deleted, and nothing of what
 * happened. It keeps the phone from planning or showing that day's alarm again.
 */
export type DeletedRun = { deleted: true } & (
  { kind: "wake" } | { kind: "commitment"; commitmentId: string }
);

/** One alarm's morning, made and kept on the phone and sent with an idempotent PUT. */
export type RunBody = WakeRun | CommitmentRun | DeletedRun;

export function isDeletedRun(body: RunBody): body is DeletedRun {
  return "deleted" in body && body.deleted;
}

export interface RoutineRun {
  /** Phone-made UUID (ADR 0010). */
  id: string;
  userId: string;
  day: DayKey;
  body: RunBody;
  /** The phone's clock when it last changed the run; a later one replaces an earlier one. */
  updatedAt: number;
}

/** Whether a commitment run made it on time: arrived at or before the start. */
export function arrivedOnTime(arrivedAt: number, startAt: number): boolean {
  return arrivedAt <= startAt;
}

// --- Strict reading, for what the phone sends --------------------------------------------------

/**
 * Settings as the phone sends them: every field present with the right type, and making sense
 * (`validRoutines`). Null otherwise. Unknown fields are dropped, and the shared routines' steps are
 * brought up to date in each commitment (`syncShared`).
 */
export function parseRoutines(value: unknown): Routines | null {
  if (!isObject(value) || !isObject(value.wake) || !Array.isArray(value.commitments))
    return null;
  const w = value.wake;
  if (!has(w, { on: "boolean", minutes: "number", days: "number" })) return null;
  // Added by ADR 0032: optional, so an app from before it still saves (they take the defaults).
  if (!optional(w.byDay, Array.isArray) || !optional(w.style, isStyle)) return null;
  if (!optional(w.vibrate, isBool) || !optional(value.paused, isBool)) return null;
  // Added by ADR 0036: an app from before it doesn't know.
  if (!optional(value.starterGiven, isBool)) return null;
  // Added by ADR 0049.
  if (!optional(w.offDays, isStringList)) return null;
  // Added by ADR 0050.
  if (!optional(w.dayTimes, isDayTimes)) return null;
  const commitments: Commitment[] = [];
  for (const c of value.commitments) {
    if (
      !isObject(c) ||
      !has(c, {
        id: "string",
        name: "string",
        startMinutes: "number",
        endMinutes: "number",
        days: "number",
        bufferMinutes: "number",
        on: "boolean",
      }) ||
      !Array.isArray(c.tasks) ||
      !optional(c.style, isStyle) ||
      !optional(c.vibrate, isBool) ||
      // Added by ADR 0043.
      !optional(c.tripMinutes, isInt) ||
      !optional(c.date, (v) => typeof v === "string") ||
      !optional(c.skips, isStringList) ||
      !optional(c.wakeMinutes, isInt) ||
      // Added by ADR 0049.
      !optional(c.offDays, isStringList) ||
      // Added by ADR 0050.
      !optional(c.dayTimes, isDayTimes)
    ) {
      return null;
    }
    const tasks = parseAll(c.tasks, parseTask);
    // Added by ADR 0033: optional, so an app from before it still saves.
    const uses = parseAll(c.uses ?? [], parseUse);
    if (!tasks || !uses) return null;
    commitments.push({
      id: c.id as string,
      name: c.name as string,
      startMinutes: c.startMinutes as number,
      endMinutes: c.endMinutes as number,
      days: c.days as number,
      bufferMinutes: c.bufferMinutes as number,
      on: c.on as boolean,
      tasks,
      uses,
      style: (c.style as AlertStyle | undefined) ?? "alarm",
      vibrate: (c.vibrate as boolean | undefined) ?? true,
      ...dayFieldsFrom(c),
    });
  }
  const byDay = (w.byDay as unknown[] | undefined) ?? USUAL_EVERY_DAY;
  if (!byDay.every((m) => m === null || typeof m === "number")) return null;
  const shared = parseAll(value.shared ?? [], parseShared);
  if (!shared) return null;
  const routines = syncShared({
    wake: {
      on: w.on as boolean,
      minutes: w.minutes as number,
      days: w.days as number,
      byDay: byDay as (number | null)[],
      style: (w.style as AlertStyle | undefined) ?? "alarm",
      vibrate: (w.vibrate as boolean | undefined) ?? true,
      ...changedDaysFrom(w),
    },
    commitments,
    shared,
    starterGiven: (value.starterGiven as boolean | undefined) ?? false,
    paused: (value.paused as boolean | undefined) ?? false,
  });
  return validRoutines(routines) ? routines : null;
}

const isDayTimes = (value: unknown): boolean =>
  isObject(value) && Object.values(value).every(isInt);

/** Every entry of a list, or null when it isn't one or any entry is wrong. */
function parseAll<T>(value: unknown, parse: (x: unknown) => T | null): T[] | null {
  if (!Array.isArray(value)) return null;
  const out: T[] = [];
  for (const x of value) {
    const parsed = parse(x);
    if (parsed === null) return null;
    out.push(parsed);
  }
  return out;
}

function parseTask(t: unknown): RoutineTask | null {
  if (
    !isObject(t) ||
    !has(t, { id: "string", name: "string", minutes: "number" }) ||
    // Added after ADR 0031's decision 17: optional, so an older app still saves.
    !optional(t.items, isStringList) ||
    !optional(t.link, isLink)
  ) {
    return null;
  }
  // The checks above cover every field, so the lenient reader loses nothing but unknown ones. It
  // refuses only minutes that aren't whole.
  return taskFrom(t);
}

function parseUse(u: unknown): RoutineUse | null {
  return isObject(u) && typeof u.routineId === "string" && isStringList(u.leftOut)
    ? { routineId: u.routineId, leftOut: u.leftOut as string[] }
    : null;
}

function parseShared(x: unknown): SharedRoutine | null {
  if (!isObject(x) || !has(x, { id: "string", name: "string" })) return null;
  const tasks = parseAll(x.tasks, parseTask);
  return tasks && { id: x.id as string, name: x.name as string, tasks };
}

const TIME = (v: unknown) => typeof v === "number" && Number.isInteger(v) && v >= 0;
const TIME_OR_NULL = (v: unknown) => v === null || TIME(v);
const COUNT = (v: unknown) =>
  typeof v === "number" && Number.isInteger(v) && v >= 0 && v <= 1000;
const TEXT = (v: unknown) => typeof v === "string" && v.length > 0 && v.length <= 64;
const NAME = (v: unknown) => typeof v === "string" && v.length <= LIMITS.nameLength;
const STATUSES: readonly unknown[] = ["done", "skipped", "later"];

/** A deleted run: anything else sent with it is dropped. */
function parseDeletedRun(value: Record<string, unknown>): DeletedRun | null {
  if (value.deleted !== true) return null;
  if (value.kind === "wake") return { kind: "wake", deleted: true };
  if (value.kind === "commitment" && TEXT(value.commitmentId)) {
    return {
      kind: "commitment",
      commitmentId: value.commitmentId as string,
      deleted: true,
    };
  }
  return null;
}

/** A run body as the phone sends it: the right shape for its `kind`, times as whole UTC ms. */
export function parseRunBody(value: unknown): RunBody | null {
  if (!isObject(value)) return null;
  if (value.deleted !== undefined) return parseDeletedRun(value);
  if (value.kind === "wake") {
    const ok =
      TIME(value.rangAt) &&
      COUNT(value.snoozes) &&
      TIME_OR_NULL(value.upAt) &&
      TIME_OR_NULL(value.stillUpAt) &&
      typeof value.rangAgain === "boolean";
    return ok
      ? {
          kind: "wake",
          rangAt: value.rangAt as number,
          snoozes: value.snoozes as number,
          upAt: value.upAt as number | null,
          stillUpAt: value.stillUpAt as number | null,
          rangAgain: value.rangAgain as boolean,
        }
      : null;
  }
  if (value.kind === "commitment") {
    if (
      !TEXT(value.commitmentId) ||
      !TIME(value.rangAt) ||
      !COUNT(value.snoozedMinutes) ||
      !TIME_OR_NULL(value.startedAt) ||
      !TIME_OR_NULL(value.arrivedAt) ||
      !optional(value.leftAt, TIME) ||
      typeof value.skipped !== "boolean" ||
      !Array.isArray(value.tasks) ||
      value.tasks.length > LIMITS.tasks
    ) {
      return null;
    }
    const tasks: TaskEvent[] = [];
    for (const t of value.tasks) {
      if (
        !isObject(t) ||
        !TEXT(t.taskId) ||
        !NAME(t.name) ||
        !COUNT(t.plannedMinutes) ||
        !STATUSES.includes(t.status) ||
        !TIME_OR_NULL(t.startedAt) ||
        !TIME(t.at)
      ) {
        return null;
      }
      tasks.push({
        taskId: t.taskId as string,
        name: t.name as string,
        plannedMinutes: t.plannedMinutes as number,
        status: t.status as TaskStatus,
        startedAt: t.startedAt as number | null,
        at: t.at as number,
      });
    }
    const plan = value.plan === undefined ? undefined : parseRunPlan(value.plan);
    const once = value.once === undefined ? undefined : parseOnce(value.once);
    if (plan === null || once === null) return null;
    return {
      kind: "commitment",
      commitmentId: value.commitmentId as string,
      rangAt: value.rangAt as number,
      snoozedMinutes: value.snoozedMinutes as number,
      startedAt: value.startedAt as number | null,
      arrivedAt: value.arrivedAt as number | null,
      skipped: value.skipped as boolean,
      tasks,
      ...(value.leftAt !== undefined && { leftAt: value.leftAt as number }),
      ...(plan && { plan }),
      ...(once && { once }),
    };
  }
  return null;
}

const ONCE_OF: readonly unknown[] = ["commitment", "routine", "other"];
const READY_AIM = (v: unknown) => v === "ready" || v === "there";

function parseOnce(value: unknown): OnceRun | null {
  if (
    !isObject(value) ||
    !ONCE_OF.includes(value.of) ||
    typeof value.timed !== "boolean" ||
    !TIME(value.endAt) ||
    !optional(value.aim, READY_AIM)
  ) {
    return null;
  }
  return {
    of: value.of as OnceOf,
    timed: value.timed,
    endAt: value.endAt as number,
    ...(value.aim !== undefined && { aim: value.aim as ReadyAim }),
  };
}

function parseRunPlan(value: unknown): RunPlan | null {
  if (
    !isObject(value) ||
    !NAME(value.name) ||
    !TIME(value.startAt) ||
    !Array.isArray(value.tasks) ||
    value.tasks.length > LIMITS.tasks ||
    !optional(value.leaveAt, TIME) ||
    !optional(value.oneTime, isBool)
  ) {
    return null;
  }
  const tasks: RunPlan["tasks"] = [];
  for (const t of value.tasks) {
    if (!isObject(t) || !TEXT(t.id) || !NAME(t.name) || !COUNT(t.minutes)) return null;
    tasks.push({
      id: t.id as string,
      name: t.name as string,
      minutes: t.minutes as number,
    });
  }
  return {
    name: value.name as string,
    startAt: value.startAt as number,
    tasks,
    ...(value.leaveAt !== undefined && { leaveAt: value.leaveAt as number }),
    ...(value.oneTime === true && { oneTime: true }),
  };
}

const isBool = (v: unknown) => typeof v === "boolean";
const isStringList = (v: unknown) =>
  Array.isArray(v) && v.every((x) => typeof x === "string");
const isLink = (v: unknown) =>
  isObject(v) &&
  typeof v.routineId === "string" &&
  Array.isArray(v.changed) &&
  v.changed.every((f) => TASK_FIELDS.includes(f as TaskField));
const isStyle = (v: unknown) => ALERT_STYLES.includes(v as AlertStyle);
const optional = (v: unknown, ok: (v: unknown) => boolean) => v === undefined || ok(v);

function has(o: Record<string, unknown>, shape: Record<string, string>): boolean {
  return Object.entries(shape).every(([k, type]) => typeof o[k] === type);
}

function isObject(v: unknown): v is Record<string, unknown> {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}
const isInt = (v: unknown): v is number => typeof v === "number" && Number.isInteger(v);
const bool = (v: unknown, fallback: boolean) => (typeof v === "boolean" ? v : fallback);
const int = (v: unknown, fallback: number) =>
  typeof v === "number" && Number.isInteger(v) ? v : fallback;
