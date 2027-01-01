// Unit seam: src/core/routines.ts, the wake alarm and time commitment rules (ADR 0031). The Dart
// port is checked against the same answers through test/fixtures/core-cases.json.
import { describe, expect, it } from "vitest";

import {
  DEFAULT_ROUTINES,
  paceMinutes,
  parseRoutines,
  parseRunBody,
  ringMinutes,
  rings,
  type Routines,
  snoozeFor,
  syncShared,
  taskRisks,
  wakeMinutesOn,
} from "../src/core/routines.ts";

const gym = DEFAULT_ROUTINES.commitments[0]!;

describe("routine rules (ADR 0031)", () => {
  it("ring the gym alarm at 8:30 − 30 min of tasks − 5 min buffer = 7:55", () => {
    expect(ringMinutes(gym)).toBe(7 * 60 + 55);
  });

  it("count pace from the open tasks, and colour each by whether it fits", () => {
    // 27 minutes left for 5 + 3 + 5 + 2 + 5 + 10: the last one starts at 20 and can't finish.
    expect(paceMinutes(27, gym.tasks)).toBe(-3);
    expect(taskRisks(gym.tasks, 27)).toEqual([
      "fits",
      "fits",
      "fits",
      "fits",
      "fits",
      "wontFinish",
    ]);
    expect(taskRisks(gym.tasks, 15)).toEqual([
      "fits",
      "fits",
      "fits",
      "fits",
      "wontReach",
      "wontReach",
    ]);
  });

  it("shorten the snooze each ring, then offer none", () => {
    expect([0, 1, 2, 3, 4].map(snoozeFor)).toEqual([9, 7, 5, 3, null]);
  });
});

describe("shared routines (ADR 0033)", () => {
  const step = (id: string, minutes = 2) => ({ id, name: id, minutes, items: [] });
  const link = { routineId: "ready", changed: [] };
  const withRoutine = (tasks: Routines["commitments"][0]["tasks"]): Routines => ({
    ...DEFAULT_ROUTINES,
    shared: [
      { id: "ready", name: "Getting ready", tasks: [step("teeth"), step("face")] },
    ],
    commitments: [{ ...gym, tasks, uses: [{ routineId: "ready", leftOut: [] }] }],
  });

  it("move the alarm when a shared step is added, and keep the plan's own order", () => {
    const before = withRoutine([step("prep"), step("bag"), { ...step("teeth"), link }]);
    const after = syncShared(before);
    expect(after.commitments[0]!.tasks.map((t) => t.id)).toEqual([
      "prep",
      "bag",
      "teeth",
      "face",
    ]);
    expect(ringMinutes(after.commitments[0]!)).toBe(
      ringMinutes(before.commitments[0]!) - 2,
    );
  });

  it("open every list with Mental preparation, once and first (ADR 0054)", () => {
    const list = (tasks: Routines["commitments"][0]["tasks"], start = 8 * 60) =>
      syncShared({
        ...withRoutine([]),
        commitments: [
          { ...gym, tasks, uses: [], startMinutes: start },
          { ...gym, id: "swim", tasks: [step("towel")], uses: [] },
        ],
      }).commitments.map((c) => c.tasks.map((t) => `${t.id} ${t.minutes}`));
    expect(list([step("bag")])[0]).toEqual(["prep 5", "bag 2"]);
    // Moved down, it is back on top; a list that hasn't said takes the same minutes.
    expect(list([step("bag"), step("prep", 8)])).toEqual([
      ["prep 8", "bag 2"],
      ["prep 8", "towel 2"],
    ]);
    // Nothing to get ready, and no room for it before midnight.
    expect(list([step("prep")])[0]).toEqual([]);
    expect(list([step("bag")], 9)[0]).toEqual(["bag 2"]);
  });

  it("refuse a step that makes a plan too long to ring the same day", () => {
    const early = withRoutine([step("bag")]);
    early.commitments[0] = { ...early.commitments[0]!, startMinutes: 15 };
    expect(parseRoutines(early)).not.toBeNull();
    early.shared[0]!.tasks.push(step("shave", 20));
    expect(parseRoutines(early)).toBeNull();
  });
});

describe("strict reading of what the phone sends", () => {
  it("takes whole, sensible settings and drops unknown fields", () => {
    expect(parseRoutines({ ...DEFAULT_ROUTINES, extra: true })).toEqual(
      DEFAULT_ROUTINES,
    );
    expect(parseRoutines({ wake: DEFAULT_ROUTINES.wake })).toBeNull();
    expect(
      parseRoutines({ ...DEFAULT_ROUTINES, commitments: [{ ...gym, on: "yes" }] }),
    ).toBeNull();
  });

  it("keeps something set just once, and refuses a wrong kind in it (ADR 0043)", () => {
    const movie = {
      ...gym,
      id: "movie",
      days: 0,
      tripMinutes: 30,
      date: "2026-12-25",
      skips: ["gym"],
      wakeMinutes: 400,
    };
    const sent = { ...DEFAULT_ROUTINES, commitments: [gym, movie] };
    expect(parseRoutines(sent)).toEqual(sent);
    for (const wrong of [
      { tripMinutes: "30" },
      { date: 20261225 },
      { date: "2026-13-01" },
      { skips: "gym" },
      { wakeMinutes: 6.5 },
    ]) {
      expect(
        parseRoutines({ ...sent, commitments: [{ ...movie, ...wrong }] }),
      ).toBeNull();
    }
  });

  it("keeps skipped days, and refuses a wrong kind of them (ADR 0049)", () => {
    const sent = {
      ...DEFAULT_ROUTINES,
      wake: { ...DEFAULT_ROUTINES.wake, offDays: ["2026-12-29"] },
      commitments: [{ ...gym, offDays: ["2026-12-29"] }],
    };
    expect(parseRoutines(sent)).toEqual(sent);
    for (const offDays of ["2026-12-29", [20261229], ["2026-13-01"]]) {
      expect(parseRoutines({ ...sent, wake: { ...sent.wake, offDays } })).toBeNull();
      expect(parseRoutines({ ...sent, commitments: [{ ...gym, offDays }] })).toBeNull();
    }
  });

  it("keeps days at another time, and refuses a wrong kind of them (ADR 0050)", () => {
    const dayTimes = { "2026-12-29": 600 };
    const sent = {
      ...DEFAULT_ROUTINES,
      wake: { ...DEFAULT_ROUTINES.wake, dayTimes },
      commitments: [{ ...gym, dayTimes }],
    };
    expect(parseRoutines(sent)).toEqual(sent);
    for (const wrong of [[600], { "2026-12-29": "10" }, { "2026-13-01": 600 }]) {
      const wake = { ...sent.wake, dayTimes: wrong };
      expect(parseRoutines({ ...sent, wake })).toBeNull();
      expect(
        parseRoutines({ ...sent, commitments: [{ ...gym, dayTimes: wrong }] }),
      ).toBeNull();
    }
  });

  it("reads each kind of run body and refuses anything else", () => {
    const wake = {
      kind: "wake",
      rangAt: 1,
      snoozes: 0,
      upAt: 2,
      stillUpAt: null,
      rangAgain: false,
    };
    expect(parseRunBody({ ...wake, extra: 1 })).toEqual(wake);
    expect(parseRunBody({ ...wake, rangAt: 1.5 })).toBeNull();
    expect(parseRunBody({ ...wake, kind: "nap" })).toBeNull();
    const task = {
      taskId: "t",
      name: "T",
      plannedMinutes: 3,
      status: "later",
      startedAt: null,
      at: 9,
    };
    const commitment = {
      kind: "commitment",
      commitmentId: "gym",
      rangAt: 1,
      snoozedMinutes: 0,
      startedAt: null,
      arrivedAt: null,
      skipped: true,
      tasks: [task],
    };
    expect(parseRunBody(commitment)).toEqual(commitment);
    // The plan it rang for, from apps that send it.
    const plan = {
      name: "Gym",
      startAt: 5,
      tasks: [{ id: "teeth", name: "Brush my teeth", minutes: 3 }],
    };
    expect(parseRunBody({ ...commitment, plan })).toEqual({ ...commitment, plan });
    expect(
      parseRunBody({ ...commitment, plan: { ...plan, startAt: "8:20" } }),
    ).toBeNull();
    expect(
      parseRunBody({ ...commitment, tasks: [{ ...task, status: "maybe" }] }),
    ).toBeNull();
    // With a trip, just once, and when they left (ADR 0043).
    const away = {
      ...commitment,
      leftAt: 4,
      plan: { ...plan, leaveAt: 3, oneTime: true },
    };
    expect(parseRunBody(away)).toEqual(away);
    expect(parseRunBody({ ...away, leftAt: "2:25" })).toBeNull();
    expect(parseRunBody({ ...away, plan: { ...plan, leaveAt: null } })).toBeNull();
    // Started or planned by hand (ADR 0042).
    const once = { of: "routine", timed: false, endAt: 7 };
    expect(parseRunBody({ ...commitment, once: { ...once, extra: 1 } })).toEqual({
      ...commitment,
      once,
    });
    // Against a time, right away (ADR 0044).
    const rush = { ...commitment, once: { ...once, timed: true, aim: "there" } };
    expect(parseRunBody(rush)).toEqual(rush);
    for (const wrong of [
      { of: "nap" },
      { timed: "no" },
      { endAt: 1.5 },
      { aim: "soon" },
    ]) {
      expect(parseRunBody({ ...commitment, once: { ...once, ...wrong } })).toBeNull();
    }
  });
});

describe("each day's wake time and each stop's style (ADR 0032)", () => {
  const wake = {
    ...DEFAULT_ROUTINES.wake,
    byDay: [null, 420, null, null, null, 540, null],
  };

  it("use a day's own wake time, else the usual one", () => {
    expect(wakeMinutesOn(wake, 1)).toBe(7 * 60 + 45);
    expect(wakeMinutesOn(wake, 2)).toBe(7 * 60);
    expect(wakeMinutesOn(wake, 6)).toBe(9 * 60);
    expect(wakeMinutesOn(wake, 7)).toBe(7 * 60 + 45);
  });

  it("ring alarms and notifications, never a quiet stop, and nothing while paused", () => {
    expect(rings(DEFAULT_ROUTINES, "alarm")).toBe(true);
    expect(rings(DEFAULT_ROUTINES, "notification")).toBe(true);
    expect(rings(DEFAULT_ROUTINES, "quiet")).toBe(false);
    expect(rings({ ...DEFAULT_ROUTINES, paused: true }, "alarm")).toBe(false);
  });
});
