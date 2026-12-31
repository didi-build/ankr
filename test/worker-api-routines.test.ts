// Seam: the routines routes in src/worker/api.ts (ADR 0031; unit: `createApi` with plain Requests,
// on the in-memory EntryRepo, test/api-harness.ts). Storage itself is covered by the EntryRepo
// contract (test/entry-repo-contract.ts), which the D1 adapter passes too.
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { DEFAULT_ROUTINES, type Routines } from "../src/core/routines.ts";
import { MAX_RANGE_DAYS } from "../src/worker/api.ts";
import { ALICE, at, BOB, setup } from "./api-harness.ts";

const gym = DEFAULT_ROUTINES.commitments[0]!;
const setUp: Routines = {
  wake: { ...DEFAULT_ROUTINES.wake, on: true, minutes: 7 * 60 + 45, days: 0b1111111 },
  commitments: [{ ...gym, days: 0b0010101 }],
  shared: DEFAULT_ROUTINES.shared,
  starterGiven: true,
  paused: false,
};

const wakeRun = (updatedAt: number, snoozes = 0) => ({
  day: "2026-12-14",
  updatedAt,
  body: {
    kind: "wake",
    rangAt: at("2026-12-14T12:45:00Z"),
    snoozes,
    upAt: null,
    stillUpAt: null,
    rangAgain: false,
  },
});

describe("GET and PUT /api/routines", () => {
  it("answers the defaults before any are set, then the caller's own", async () => {
    const { call } = setup();
    expect(await (await call("GET", "/api/routines")).json()).toEqual(DEFAULT_ROUTINES);
    const put = await call("PUT", "/api/routines", { body: { ...setUp, extra: 1 } });
    expect(put.status).toBe(200);
    expect(await put.json()).toEqual(setUp);
    expect(await (await call("GET", "/api/routines")).json()).toEqual(setUp);
    expect(await (await call("GET", "/api/routines", { user: BOB })).json()).toEqual(
      DEFAULT_ROUTINES,
    );
  });

  it("keeps each day's wake time, each stop's style and the pause (ADR 0032)", async () => {
    const { call } = setup();
    const body: Routines = {
      wake: {
        ...setUp.wake,
        byDay: [null, 420, null, null, null, 540, null],
        style: "notification",
        vibrate: false,
      },
      commitments: [{ ...gym, style: "quiet", vibrate: false }],
      shared: DEFAULT_ROUTINES.shared,
      starterGiven: true,
      paused: true,
    };
    expect(await (await call("PUT", "/api/routines", { body })).json()).toEqual(body);
    expect(await (await call("GET", "/api/routines")).json()).toEqual(body);
  });

  it("takes settings from an app that predates ADR 0032, with the new fields' defaults", async () => {
    const { call } = setup();
    // From before shared routines and the starter one too (ADR 0033, 0036).
    const tasks = gym.tasks.map(({ id, name, minutes, items }) => ({
      id,
      name,
      minutes,
      items,
    }));
    const old = {
      wake: { on: true, minutes: 465, days: 31 },
      commitments: [
        {
          id: gym.id,
          name: gym.name,
          startMinutes: gym.startMinutes,
          endMinutes: gym.endMinutes,
          days: 21,
          bufferMinutes: gym.bufferMinutes,
          on: true,
          tasks,
        },
      ],
    };
    const put = await call("PUT", "/api/routines", { body: old });
    expect(put.status).toBe(200);
    expect(await put.json()).toEqual({
      wake: { ...DEFAULT_ROUTINES.wake, on: true, minutes: 465, days: 31 },
      commitments: [{ ...gym, days: 21, tasks, uses: [] }],
      shared: [],
      starterGiven: false,
      paused: false,
    });
    // Read back, its own teeth and clothes steps are the starter routine's.
    expect(await (await call("GET", "/api/routines")).json()).toEqual({
      ...DEFAULT_ROUTINES,
      wake: { ...DEFAULT_ROUTINES.wake, on: true, minutes: 465, days: 31 },
      commitments: [{ ...gym, days: 21 }],
    });
  });

  it("brings a shared routine's steps up to date in each commitment (ADR 0033)", async () => {
    const { call } = setup();
    const teeth = { id: "teeth", name: "Brush teeth", minutes: 3, items: [] };
    const keys = { id: "keys", name: "Find my keys", minutes: 1, items: [] };
    const link = { routineId: "ready", changed: [] };
    // Every list opens with it (ADR 0054).
    const prep = gym.tasks[0]!;
    const body: Routines = {
      ...setUp,
      shared: [{ id: "ready", name: "Getting ready", tasks: [teeth] }],
      commitments: [
        {
          ...gym,
          // An older copy of the step, as a phone that was offline might send it.
          tasks: [{ ...teeth, minutes: 9, link }],
          uses: [{ routineId: "ready", leftOut: [] }],
        },
        {
          ...gym,
          id: "friends",
          tasks: [keys],
          uses: [{ routineId: "ready", leftOut: [] }],
        },
      ],
    };
    const put = await call("PUT", "/api/routines", { body });
    expect(put.status).toBe(200);
    const saved = (await put.json()) as Routines;
    expect(saved.commitments[0]!.tasks).toEqual([prep, { ...teeth, link }]);
    expect(saved.commitments[1]!.tasks).toEqual([prep, { ...teeth, link }, keys]);
    expect(await (await call("GET", "/api/routines")).json()).toEqual(saved);
  });

  it("refuses settings that are missing a field or don't make sense", async () => {
    const { call } = setup();
    const noWake: Record<string, unknown> = { ...setUp };
    delete noWake.wake;
    for (const body of [
      noWake,
      { ...setUp, wake: { ...setUp.wake, minutes: "7:45" } },
      { ...setUp, commitments: [{ ...gym, tasks: [{ id: "a", name: "A" }] }] },
      { ...setUp, commitments: [{ ...gym, startMinutes: 10 }] },
      { ...setUp, commitments: [{ ...gym, bufferMinutes: 2.5 }] },
      { ...setUp, wake: { ...setUp.wake, byDay: [480] } },
      { ...setUp, wake: { ...setUp.wake, byDay: "monday" } },
      { ...setUp, wake: { ...setUp.wake, style: "loud" } },
      { ...setUp, commitments: [{ ...gym, vibrate: "no" }] },
      { ...setUp, paused: 1 },
      { ...setUp, shared: "ready" },
      { ...setUp, shared: [{ id: "ready", name: "Getting ready" }] },
      { ...setUp, commitments: [{ ...gym, uses: [{ routineId: "ready" }] }] },
      {
        ...setUp,
        commitments: [
          {
            ...gym,
            tasks: [
              { ...gym.tasks[0]!, link: { routineId: "ready", changed: ["colour"] } },
            ],
          },
        ],
      },
    ]) {
      const answer = await call("PUT", "/api/routines", { body });
      expect(answer.status, JSON.stringify(body)).toBe(400);
      expect(await answer.json()).toEqual({
        error: "invalid_request",
        field: "routines",
      });
    }
  });
});

describe("PUT /api/runs/{id} and GET /api/runs", () => {
  it("stores a run, keeps the newest copy, and lists runs by day", async () => {
    const { call } = setup();
    const id = randomUUID();
    const first = await call("PUT", `/api/runs/${id}`, { body: wakeRun(1000) });
    expect(first.status).toBe(200);
    expect(await first.json()).toEqual({ id, stored: true });
    await call("PUT", `/api/runs/${id}`, { body: wakeRun(2000, 2) });
    const late = await call("PUT", `/api/runs/${id}`, { body: wakeRun(1000) });
    expect(await late.json()).toEqual({ id, stored: false });

    const list = await call("GET", "/api/runs?from=2026-12-14&to=2026-12-20");
    expect(await list.json()).toEqual({
      from: "2026-12-14",
      to: "2026-12-20",
      runs: [{ id, ...wakeRun(2000, 2) }],
    });
    const bobs = await call("GET", "/api/runs?from=2026-12-14&to=2026-12-20", {
      user: BOB,
    });
    expect(((await bobs.json()) as { runs: unknown[] }).runs).toEqual([]);
  });

  it("stores a commitment's checklist", async () => {
    const { call } = setup();
    const id = randomUUID();
    const body = {
      day: "2026-12-14",
      updatedAt: 5,
      body: {
        kind: "commitment",
        commitmentId: "gym",
        rangAt: 1,
        snoozedMinutes: 5,
        startedAt: 2,
        arrivedAt: 4,
        skipped: false,
        tasks: [
          {
            taskId: "teeth",
            name: "Brush my teeth",
            plannedMinutes: 3,
            status: "done",
            startedAt: 2,
            at: 3,
          },
          {
            taskId: "bag",
            name: "Pack my gym bag",
            plannedMinutes: 5,
            status: "skipped",
            startedAt: null,
            at: 3,
          },
        ],
      },
    };
    expect((await call("PUT", `/api/runs/${id}`, { body })).status).toBe(200);
    const list = await call("GET", "/api/runs?from=2026-12-14&to=2026-12-14");
    expect(((await list.json()) as { runs: unknown[] }).runs).toEqual([
      { id, ...body },
    ]);
  });

  it("keeps only the mark of a deleted run, for good (ADR 0040)", async () => {
    const { call } = setup();
    const id = randomUUID();
    await call("PUT", `/api/runs/${id}`, { body: wakeRun(1000) });
    const deleted = {
      day: "2026-12-14",
      updatedAt: 2000,
      body: { kind: "wake", deleted: true },
    };
    const put = await call("PUT", `/api/runs/${id}`, {
      body: { ...deleted, body: { ...wakeRun(1).body, ...deleted.body } },
    });
    expect(await put.json()).toEqual({ id, stored: true });
    const later = await call("PUT", `/api/runs/${id}`, { body: wakeRun(3000) });
    expect(await later.json()).toEqual({ id, stored: false });
    const list = await call("GET", "/api/runs?from=2026-12-14&to=2026-12-14");
    expect(((await list.json()) as { runs: unknown[] }).runs).toEqual([
      { id, ...deleted },
    ]);
  });

  it("answers 409 when the id is another user's run", async () => {
    const { call } = setup();
    const id = randomUUID();
    await call("PUT", `/api/runs/${id}`, { body: wakeRun(1000), user: ALICE });
    const answer = await call("PUT", `/api/runs/${id}`, {
      body: wakeRun(2000),
      user: BOB,
    });
    expect(answer.status).toBe(409);
    expect(await answer.json()).toEqual({ error: "id_taken", field: "id" });
  });

  it("refuses a bad id, day, time or body, and a range that is too long", async () => {
    const { call } = setup();
    const id = randomUUID();
    const cases: Array<[string, unknown, string]> = [
      ["not-a-uuid", wakeRun(1), "id"],
      [id, { ...wakeRun(1), day: "14 Dec" }, "day"],
      [id, { ...wakeRun(1), updatedAt: -1 }, "updatedAt"],
      [id, { ...wakeRun(1), body: { kind: "nap" } }, "body"],
      [id, { ...wakeRun(1), body: { kind: "commitment", deleted: true } }, "body"],
      [id, { ...wakeRun(1), body: { ...wakeRun(1).body, deleted: false } }, "body"],
      [id, { ...wakeRun(1), body: { ...wakeRun(1).body, snoozes: "two" } }, "body"],
    ];
    for (const [runId, body, field] of cases) {
      const answer = await call("PUT", `/api/runs/${runId}`, { body });
      expect(answer.status, JSON.stringify(body)).toBe(400);
      expect(await answer.json()).toEqual({ error: "invalid_request", field });
    }
    const tooLong = await call(
      "GET",
      `/api/runs?from=2026-01-01&to=2026-0${Math.ceil(MAX_RANGE_DAYS / 30) + 2}-01`,
    );
    expect(tooLong.status).toBe(400);
  });
});
