// The wake alarm and time commitments (ADR 0031): what is set up in Settings › My rhythm, the
// rules that turn it into alarm times, and what one morning's run records. Saved on the server
// (`PUT /api/routines`, `PUT /api/runs/{id}`) and on the phone first; the Flutter app's Dart port
// gives the same answers (test/fixtures/core-cases.json, area `routines`).
//
// A commitment is something at a fixed time (the gym at 8:30). It has get-ready tasks with rough
// minutes, and its alarm rings early enough to do them all: start − tasks − buffer. The wake
// alarm is separate and only gets you up.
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
   * shown under the task while it's current, with no time and no tick (Didi, 2026-12-22).
   */
  items: string[];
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
  /** How its alarm reaches you (ADR 0032). */
  style: AlertStyle;
  vibrate: boolean;
}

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
}

/** What Settings › My rhythm saves for the wake alarm and the commitments. */
export interface Routines {
  wake: WakeAlarm;
  commitments: Commitment[];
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

/**
 * Before anything is set up: no alarm rings. The gym is there with the prototype's tasks so
 * Settings has something to start from, but on no days until Didi picks them.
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
        { id: "teeth", name: "Brush my teeth", minutes: 3, items: [] },
        { id: "clothes", name: "Put on gym clothes", minutes: 5, items: [] },
        { id: "water", name: "Fill my water bottle", minutes: 2, items: [] },
        { id: "bag", name: "Pack my gym bag", minutes: 5, items: [] },
        { id: "out", name: "Head out to the gym", minutes: 10, items: [] },
      ],
      style: "alarm",
      vibrate: true,
    },
  ],
};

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
  commitments: 10,
  tasks: 20,
  taskItems: 8,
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

/** When the commitment's alarm rings: its start, less every task, less the buffer. */
export function ringMinutes(c: Commitment): number {
  return c.startMinutes - taskMinutes(c.tasks) - c.bufferMinutes;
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

/** The commitments that ring on a day, by ring time. */
export function commitmentsOn(r: Routines, day: DayKey): Commitment[] {
  const weekday = isoWeekday(day);
  return r.commitments
    .filter((c) => c.on && appliesOn(c.days, weekday))
    .sort((a, b) => ringMinutes(a) - ringMinutes(b));
}

/** Whether the wake alarm is set for a day (it shows on Today even when quiet or paused). */
export function wakesOn(r: Routines, day: DayKey): boolean {
  return r.wake.on && appliesOn(r.wake.days, isoWeekday(day));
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
 * buffer of 0 to 60, unique ids, and an alarm that rings on the same day (not before midnight).
 */
export function validRoutines(r: Routines): boolean {
  const minuteOfDay = (n: number) => Number.isInteger(n) && n >= 0 && n < 24 * 60;
  const mask = (n: number) => Number.isInteger(n) && n >= 0 && n <= EVERY_DAY;
  const name = (s: string) => s.trim().length > 0 && s.length <= LIMITS.nameLength;
  const id = (s: string) => /^[A-Za-z0-9_-]{1,64}$/.test(s);
  const between = (n: number, [lo, hi]: readonly [number, number]) =>
    Number.isInteger(n) && n >= lo && n <= hi;
  if (!minuteOfDay(r.wake.minutes) || !mask(r.wake.days)) return false;
  if (r.wake.byDay.length !== 7) return false;
  if (!r.wake.byDay.every((m) => m === null || minuteOfDay(m))) return false;
  const styles = [r.wake.style, ...r.commitments.map((c) => c.style)];
  if (!styles.every((x) => ALERT_STYLES.includes(x))) return false;
  if (r.commitments.length > LIMITS.commitments) return false;
  if (new Set(r.commitments.map((c) => c.id)).size !== r.commitments.length)
    return false;
  return r.commitments.every(
    (c) =>
      id(c.id) &&
      name(c.name) &&
      minuteOfDay(c.startMinutes) &&
      minuteOfDay(c.endMinutes) &&
      c.startMinutes < c.endMinutes &&
      mask(c.days) &&
      between(c.bufferMinutes, LIMITS.bufferMinutes) &&
      c.tasks.length <= LIMITS.tasks &&
      new Set(c.tasks.map((t) => t.id)).size === c.tasks.length &&
      c.tasks.every(
        (t) =>
          id(t.id) &&
          name(t.name) &&
          between(t.minutes, LIMITS.taskMinutes) &&
          t.items.length <= LIMITS.taskItems &&
          t.items.every(name),
      ) &&
      ringMinutes(c) >= 0,
  );
}

/**
 * Reads a saved value, field by field: anything missing or of the wrong kind takes the default,
 * so a newer field never breaks an older row. A commitment or task that can't be read is dropped.
 */
export function routinesFrom(value: unknown): Routines {
  const v = isObject(value) ? value : {};
  const w = isObject(v.wake) ? v.wake : {};
  const d = DEFAULT_ROUTINES;
  return {
    wake: {
      on: bool(w.on, d.wake.on),
      minutes: int(w.minutes, d.wake.minutes),
      days: int(w.days, d.wake.days),
      byDay: byDayFrom(w.byDay),
      style: styleFrom(w.style),
      vibrate: bool(w.vibrate, true),
    },
    paused: bool(v.paused, false),
    commitments: Array.isArray(v.commitments)
      ? v.commitments.flatMap((c) => {
          const parsed = commitmentFrom(c);
          return parsed ? [parsed] : [];
        })
      : d.commitments,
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
    tasks: Array.isArray(value.tasks)
      ? value.tasks.flatMap((t) =>
          isObject(t) &&
          typeof t.id === "string" &&
          typeof t.name === "string" &&
          isInt(t.minutes)
            ? [
                {
                  id: t.id,
                  name: t.name,
                  minutes: t.minutes,
                  items: itemsFrom(t.items),
                },
              ]
            : [],
        )
      : [],
    style: styleFrom(value.style),
    vibrate: bool(value.vibrate, true),
  };
}

/** A task's small items: the strings of a list; anything else is none. */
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
}

export interface CommitmentRun {
  kind: "commitment";
  commitmentId: string;
  rangAt: number;
  /** Minutes pushed back with "In 5 min". */
  snoozedMinutes: number;
  /** When the checklist was started. */
  startedAt: number | null;
  /** "I'm at the gym". */
  arrivedAt: number | null;
  /** Swiped "no gym today". */
  skipped: boolean;
  tasks: TaskEvent[];
  /**
   * Kept so a later change in My rhythm (a new gym time, another task) leaves this day as it
   * was. Missing on runs from before 2026-12-22.
   */
  plan?: RunPlan;
}

/** One alarm's morning, made and kept on the phone and sent with an idempotent PUT. */
export type RunBody = WakeRun | CommitmentRun;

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
 * (`validRoutines`). Null otherwise. Unknown fields are dropped.
 */
export function parseRoutines(value: unknown): Routines | null {
  if (!isObject(value) || !isObject(value.wake) || !Array.isArray(value.commitments))
    return null;
  const w = value.wake;
  if (!has(w, { on: "boolean", minutes: "number", days: "number" })) return null;
  // Added by ADR 0032: optional, so an app from before it still saves (they take the defaults).
  if (!optional(w.byDay, Array.isArray) || !optional(w.style, isStyle)) return null;
  if (!optional(w.vibrate, isBool) || !optional(value.paused, isBool)) return null;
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
      !optional(c.vibrate, isBool)
    ) {
      return null;
    }
    const tasks: RoutineTask[] = [];
    for (const t of c.tasks) {
      if (
        !isObject(t) ||
        !has(t, { id: "string", name: "string", minutes: "number" }) ||
        // Added after ADR 0031's decision 17: optional, so an older app still saves.
        !optional(t.items, isStringList)
      ) {
        return null;
      }
      tasks.push({
        id: t.id as string,
        name: t.name as string,
        minutes: t.minutes as number,
        items: (t.items as string[] | undefined) ?? [],
      });
    }
    commitments.push({
      id: c.id as string,
      name: c.name as string,
      startMinutes: c.startMinutes as number,
      endMinutes: c.endMinutes as number,
      days: c.days as number,
      bufferMinutes: c.bufferMinutes as number,
      on: c.on as boolean,
      tasks,
      style: (c.style as AlertStyle | undefined) ?? "alarm",
      vibrate: (c.vibrate as boolean | undefined) ?? true,
    });
  }
  const byDay = (w.byDay as unknown[] | undefined) ?? USUAL_EVERY_DAY;
  if (!byDay.every((m) => m === null || typeof m === "number")) return null;
  const routines: Routines = {
    wake: {
      on: w.on as boolean,
      minutes: w.minutes as number,
      days: w.days as number,
      byDay: byDay as (number | null)[],
      style: (w.style as AlertStyle | undefined) ?? "alarm",
      vibrate: (w.vibrate as boolean | undefined) ?? true,
    },
    commitments,
    paused: (value.paused as boolean | undefined) ?? false,
  };
  return validRoutines(routines) ? routines : null;
}

const TIME = (v: unknown) => typeof v === "number" && Number.isInteger(v) && v >= 0;
const TIME_OR_NULL = (v: unknown) => v === null || TIME(v);
const COUNT = (v: unknown) =>
  typeof v === "number" && Number.isInteger(v) && v >= 0 && v <= 1000;
const TEXT = (v: unknown) => typeof v === "string" && v.length > 0 && v.length <= 64;
const NAME = (v: unknown) => typeof v === "string" && v.length <= LIMITS.nameLength;
const STATUSES: readonly unknown[] = ["done", "skipped", "later"];

/** A run body as the phone sends it: the right shape for its `kind`, times as whole UTC ms. */
export function parseRunBody(value: unknown): RunBody | null {
  if (!isObject(value)) return null;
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
    if (plan === null) return null;
    return {
      kind: "commitment",
      commitmentId: value.commitmentId as string,
      rangAt: value.rangAt as number,
      snoozedMinutes: value.snoozedMinutes as number,
      startedAt: value.startedAt as number | null,
      arrivedAt: value.arrivedAt as number | null,
      skipped: value.skipped as boolean,
      tasks,
      ...(plan && { plan }),
    };
  }
  return null;
}

function parseRunPlan(value: unknown): RunPlan | null {
  if (
    !isObject(value) ||
    !NAME(value.name) ||
    !TIME(value.startAt) ||
    !Array.isArray(value.tasks) ||
    value.tasks.length > LIMITS.tasks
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
  return { name: value.name as string, startAt: value.startAt as number, tasks };
}

const isBool = (v: unknown) => typeof v === "boolean";
const isStringList = (v: unknown) =>
  Array.isArray(v) && v.every((x) => typeof x === "string");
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
