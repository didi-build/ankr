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
  snoozeFor,
  taskRisks,
  wakeMinutesOn,
} from "../src/core/routines.ts";

const gym = DEFAULT_ROUTINES.commitments[0]!;

describe("routine rules (ADR 0031)", () => {
  it("ring the gym alarm at 8:30 − 25 min of tasks − 5 min buffer = 8:00", () => {
    expect(ringMinutes(gym)).toBe(8 * 60);
  });

  it("count pace from the open tasks, and colour each by whether it fits", () => {
    // 22 minutes left for 3 + 5 + 2 + 5 + 10: the last one starts at 15 and can't finish.
    expect(paceMinutes(22, gym.tasks)).toBe(-3);
    expect(taskRisks(gym.tasks, 22)).toEqual([
      "fits",
      "fits",
      "fits",
      "fits",
      "wontFinish",
    ]);
    expect(taskRisks(gym.tasks, 10)).toEqual([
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
