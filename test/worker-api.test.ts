// Seam: the `/api` data routes, src/worker/api.ts (unit: `createApi` called with plain Requests, on
// the in-memory EntryRepo, a fixed Clock and a stub Authenticator; ticket 5). The memory repo passes
// the same contract as the D1 one (test/entry-repo-contract.ts), so these answers hold on D1 too.
// The dev guard's on/off rule (src/worker/auth.ts) is tested here as well; that the deployed
// wiring answers 401 off localhost is in test/worker.test.ts.
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { MemoryEntryRepo } from "../src/adapters/memory/entry-repo.ts";
import type { EntryRepo } from "../src/core/ports.ts";
import { createApi, MAX_RANGE_DAYS } from "../src/worker/api.ts";
import {
  DEV_USER_ID,
  devGuard,
  devGuardEnabled,
  type Authenticator,
} from "../src/worker/auth.ts";

const TZ = "America/Toronto"; // UTC-5 in December
/** 2026-12-14 20:00 in Toronto. */
const NOW = Date.parse("2026-12-15T01:00:00Z");
const at = (iso: string) => Date.parse(iso);
/** 2026-12-15 6:00 AM in Toronto, the next morning. */
const LATER = Date.parse("2026-12-15T11:00:00Z");

const ALICE = randomUUID();
const BOB = randomUUID();

/** Signs in whoever the test names in the `x-test-user` header; no header is nobody. */
const headerAuth: Authenticator = {
  userIdFor: async (request) => request.headers.get("x-test-user"),
};

function setup(repo: EntryRepo = new MemoryEntryRepo(), now = NOW) {
  const api = createApi({ repo, clock: { now: () => now }, auth: headerAuth });
  const call = (
    method: string,
    path: string,
    options: { user?: string | null; body?: unknown } = {},
  ) => {
    const headers: Record<string, string> = {};
    const user = options.user === undefined ? ALICE : options.user;
    if (user) headers["x-test-user"] = user;
    let body: string | undefined;
    if (options.body !== undefined) {
      headers["content-type"] = "application/json";
      body =
        typeof options.body === "string" ? options.body : JSON.stringify(options.body);
    }
    return api(
      new Request(`https://ankr.didi.build${path}`, { method, headers, body }),
    );
  };
  const putEntry = (id: string, body: unknown, user?: string | null) =>
    call("PUT", `/api/entries/${id}`, { body, user });
  return { repo, call, putEntry };
}

describe("auth on the data routes", () => {
  it("answers 401 with no user, before validating anything", async () => {
    const { call } = setup();
    for (const [method, path] of [
      ["PUT", "/api/entries/not-a-uuid"],
      ["GET", "/api/days/2026-12-14"],
      ["GET", "/api/days?from=2026-12-01&to=2026-12-14"],
      ["POST", "/api/days/2026-12-14/close"],
      ["GET", "/api/settings"],
      ["PUT", "/api/settings"],
    ]) {
      const answer = await call(method!, path!, { user: null });
      expect(answer.status, `${method} ${path}`).toBe(401);
      expect(await answer.json()).toEqual({ error: "unauthorized" });
    }
  });

  it("answers 404 for an unknown path and 405 (with Allow) for a wrong method", async () => {
    const { call } = setup();
    for (const path of [
      "/api/entries",
      "/api/entries/",
      "/api/days/x/y/z",
      "/api/nope",
    ]) {
      expect((await call("GET", path)).status, path).toBe(404);
    }
    const wrong = await call("DELETE", "/api/settings");
    expect(wrong.status).toBe(405);
    expect(wrong.headers.get("allow")).toBe("GET, PUT");
    expect(
      (await call("GET", "/api/entries/" + randomUUID())).headers.get("allow"),
    ).toBe("PUT");
  });
});

describe("PUT /api/entries/{id}", () => {
  it("creates an entry (201), computing its day on the server", async () => {
    const { putEntry } = setup(new MemoryEntryRepo(), LATER);
    const id = randomUUID();
    // 1:30 AM on the 15th in Toronto: before the 5 AM cutoff, so it counts for the 14th.
    const answer = await putEntry(id, {
      startedAt: at("2026-12-15T06:30:00Z"),
      tz: TZ,
      note: "  toast  ",
    });
    expect(answer.status).toBe(201);
    expect(answer.headers.get("cache-control")).toBe("no-store");
    expect(await answer.json()).toEqual({
      id,
      startedAt: at("2026-12-15T06:30:00Z"),
      tz: TZ,
      day: "2026-12-14",
      note: "toast",
      createdAt: LATER,
    });
  });

  it("is idempotent: the same id again answers 200 with the stored entry, never a second one", async () => {
    const { putEntry, repo } = setup();
    const id = randomUUID();
    const body = { startedAt: at("2026-12-14T17:10:00Z"), tz: TZ };
    const first = await putEntry(id, body);
    const again = await putEntry(id, { ...body, note: "changed on retry" });
    expect(first.status).toBe(201);
    expect(again.status).toBe(200);
    expect(await again.json()).toEqual(await first.json());
    expect(await repo.listDay(ALICE, "2026-12-14")).toHaveLength(1);
  });

  it("answers 409 when the id is already another user's, and shows nothing of it", async () => {
    const { putEntry } = setup();
    const id = randomUUID();
    await putEntry(
      id,
      { startedAt: at("2026-12-14T17:10:00Z"), tz: TZ, note: "mine" },
      BOB,
    );
    const answer = await putEntry(id, {
      startedAt: at("2026-12-14T18:00:00Z"),
      tz: TZ,
    });
    expect(answer.status).toBe(409);
    expect(await answer.json()).toEqual({ error: "id_taken", field: "id" });
  });

  it("uses the caller's cutoff from Settings for the stored day", async () => {
    const { putEntry, call } = setup(new MemoryEntryRepo(), LATER);
    await call("PUT", "/api/settings", { body: { tz: TZ, dayCutoffMinutes: 60 } });
    // 1:30 AM local is after a 1 AM cutoff, so it counts for the 15th.
    const answer = await putEntry(randomUUID(), {
      startedAt: at("2026-12-15T06:30:00Z"),
      tz: TZ,
    });
    expect((await answer.json()).day).toBe("2026-12-15");
  });

  it("refuses bad input with 400 and the field at fault", async () => {
    const { putEntry, call } = setup();
    const ok = { startedAt: at("2026-12-14T17:10:00Z"), tz: TZ };
    const cases: Array<[string, unknown, string | undefined]> = [
      ["not-a-uuid", ok, "id"],
      [randomUUID().toUpperCase(), ok, "id"],
      [randomUUID(), { ...ok, startedAt: "noon" }, "startedAt"],
      [randomUUID(), { ...ok, startedAt: 1.5 }, "startedAt"],
      [randomUUID(), { ...ok, startedAt: at("2019-12-31T00:00:00Z") }, "startedAt"],
      [randomUUID(), { ...ok, startedAt: NOW + 2 * 3_600_000 }, "startedAt"],
      [randomUUID(), { ...ok, tz: "Mars/Olympus" }, "tz"],
      [randomUUID(), { startedAt: ok.startedAt }, "tz"],
      [randomUUID(), { ...ok, note: 42 }, "note"],
      [randomUUID(), { ...ok, note: "x".repeat(1001) }, "note"],
    ];
    for (const [id, body, field] of cases) {
      const answer = await putEntry(id, body);
      expect(answer.status, JSON.stringify(body)).toBe(400);
      expect(await answer.json()).toEqual({ error: "invalid_request", field });
    }
    for (const body of ["{not json", "[]", "null"]) {
      const answer = await call("PUT", `/api/entries/${randomUUID()}`, { body });
      expect(answer.status, body).toBe(400);
      expect(await answer.json()).toEqual({ error: "invalid_json" });
    }
  });

  it("ignores client-made derived values: day, userId and createdAt come from the server", async () => {
    const { putEntry } = setup();
    const answer = await putEntry(randomUUID(), {
      startedAt: at("2026-12-14T17:10:00Z"),
      tz: TZ,
      day: "2030-01-01",
      userId: BOB,
      createdAt: 1,
    });
    const entry = await answer.json();
    expect(entry).toMatchObject({ day: "2026-12-14", createdAt: NOW });
    expect(entry).not.toHaveProperty("userId");
  });
});

describe("GET /api/days/{day}", () => {
  it("answers the day's entries oldest first with names, gaps and night logs", async () => {
    const repo = new MemoryEntryRepo();
    const atBedtime = setup(repo, at("2026-12-15T09:00:00Z")); // 4 AM on the 15th
    const { putEntry, call } = setup(repo, LATER);
    const ids = [randomUUID(), randomUUID(), randomUUID()];
    await putEntry(ids[1]!, { startedAt: at("2026-12-14T17:10:00Z"), tz: TZ }); // 12:10 PM
    await putEntry(ids[0]!, { startedAt: at("2026-12-14T14:00:00Z"), tz: TZ }); // 9:00 AM
    await atBedtime.call("POST", "/api/days/2026-12-14/close");
    // 4:30 AM on the 15th: before the cutoff and after the close, so "during the night".
    await putEntry(ids[2]!, { startedAt: at("2026-12-15T09:30:00Z"), tz: TZ });
    const answer = await call("GET", "/api/days/2026-12-14");
    expect(answer.status).toBe(200);
    const day = await answer.json();
    expect(day.day).toBe("2026-12-14");
    expect(day.closed).toEqual({
      closedAt: at("2026-12-15T09:00:00Z"),
      closedBy: "bed",
    });
    expect(
      day.entries.map((e: { id: string; name: string; gapMs: number | null }) => [
        e.id,
        e.name,
        e.gapMs,
      ]),
    ).toEqual([
      [ids[0], "Breakfast", null],
      [ids[1], "Lunch", 3 * 3_600_000 + 10 * 60_000],
      [ids[2], "Late snack", 16 * 3_600_000 + 20 * 60_000],
    ]);
    expect(
      day.entries.map((e: { duringTheNight: boolean }) => e.duringTheNight),
    ).toEqual([false, false, true]);
  });

  it("answers an empty open day, and 400 for a day that isn't a real date", async () => {
    const { call } = setup();
    expect(await (await call("GET", "/api/days/2026-12-01")).json()).toEqual({
      day: "2026-12-01",
      closed: null,
      entries: [],
    });
    for (const bad of ["2026-02-30", "2026-1-1", "today"]) {
      const answer = await call("GET", `/api/days/${bad}`);
      expect(answer.status, bad).toBe(400);
      expect(await answer.json()).toEqual({ error: "invalid_request", field: "day" });
    }
  });

  it("never shows one user's entries or close to another", async () => {
    const { putEntry, call } = setup();
    const id = randomUUID();
    await putEntry(id, {
      startedAt: at("2026-12-14T17:10:00Z"),
      tz: TZ,
      note: "private",
    });
    await call("POST", "/api/days/2026-12-14/close");
    const bobs = await (
      await call("GET", "/api/days/2026-12-14", { user: BOB })
    ).json();
    expect(bobs).toEqual({ day: "2026-12-14", closed: null, entries: [] });
    const range = await call("GET", "/api/days?from=2026-12-01&to=2026-12-31", {
      user: BOB,
    });
    expect((await range.json()).days).toEqual([]);
  });
});

describe("GET /api/days?from=&to=", () => {
  it("answers each day in the range that has entries, oldest first", async () => {
    const { putEntry, call } = setup();
    await putEntry(randomUUID(), { startedAt: at("2026-12-14T17:10:00Z"), tz: TZ });
    await putEntry(randomUUID(), { startedAt: at("2026-12-12T14:00:00Z"), tz: TZ });
    await putEntry(randomUUID(), { startedAt: at("2026-11-30T14:00:00Z"), tz: TZ });
    const answer = await call("GET", "/api/days?from=2026-12-01&to=2026-12-14");
    expect(answer.status).toBe(200);
    const body = await answer.json();
    expect(body.from).toBe("2026-12-01");
    expect(body.to).toBe("2026-12-14");
    expect(body.days.map((d: { day: string }) => d.day)).toEqual([
      "2026-12-12",
      "2026-12-14",
    ]);
    expect(body.days[1].entries[0].name).toBe("Lunch");
  });

  it("refuses a missing, reversed or too-long range", async () => {
    const { call } = setup();
    const cases: Array<[string, string]> = [
      ["/api/days", "from"],
      ["/api/days?from=2026-12-01", "to"],
      ["/api/days?from=2026-12-14&to=2026-12-01", "to"],
      [`/api/days?from=2026-01-01&to=2026-04-03`, "to"],
    ];
    for (const [path, field] of cases) {
      const answer = await call("GET", path);
      expect(answer.status, path).toBe(400);
      expect(await answer.json()).toEqual({ error: "invalid_request", field });
    }
    // Exactly MAX_RANGE_DAYS is allowed (2026-01-01 + 91 days = 2026-04-02).
    expect(MAX_RANGE_DAYS).toBe(92);
    expect((await call("GET", "/api/days?from=2026-01-01&to=2026-04-02")).status).toBe(
      200,
    );
  });
});

describe("POST /api/days/{day}/close", () => {
  it("closes the day now with closedBy bed; a retry keeps the first close", async () => {
    const repo = new MemoryEntryRepo();
    const first = await setup(repo, NOW).call("POST", "/api/days/2026-12-14/close");
    expect(first.status).toBe(200);
    expect(await first.json()).toEqual({
      day: "2026-12-14",
      closedAt: NOW,
      closedBy: "bed",
    });
    const retry = await setup(repo, NOW + 60_000).call(
      "POST",
      "/api/days/2026-12-14/close",
    );
    expect((await retry.json()).closedAt).toBe(NOW);
  });

  it("refuses a malformed day, or one later than any time zone's today", async () => {
    const { call } = setup();
    // NOW is 2026-12-15 in UTC; the 16th is allowed (ahead zones), the 17th is not.
    expect((await call("POST", "/api/days/2026-12-16/close")).status).toBe(200);
    for (const bad of ["2026-12-17", "nope"]) {
      const answer = await call("POST", `/api/days/${bad}/close`);
      expect(answer.status, bad).toBe(400);
      expect(await answer.json()).toEqual({ error: "invalid_request", field: "day" });
    }
  });
});

describe("GET and PUT /api/settings", () => {
  it("answers tz null and the 5 AM default before the phone sets them", async () => {
    const { call } = setup();
    expect(await (await call("GET", "/api/settings")).json()).toEqual({
      tz: null,
      dayCutoffMinutes: 300,
    });
  });

  it("stores and answers the caller's settings, separately for each user", async () => {
    const { call } = setup();
    const put = await call("PUT", "/api/settings", {
      body: { tz: TZ, dayCutoffMinutes: 240, userId: BOB },
    });
    expect(put.status).toBe(200);
    expect(await put.json()).toEqual({ tz: TZ, dayCutoffMinutes: 240 });
    expect(await (await call("GET", "/api/settings")).json()).toEqual({
      tz: TZ,
      dayCutoffMinutes: 240,
    });
    expect((await (await call("GET", "/api/settings", { user: BOB })).json()).tz).toBe(
      null,
    );
  });

  it("refuses an unknown zone or a cutoff outside midnight to noon", async () => {
    const { call } = setup();
    const cases: Array<[unknown, string]> = [
      [{ tz: "Nowhere/City", dayCutoffMinutes: 300 }, "tz"],
      [{ tz: TZ, dayCutoffMinutes: -1 }, "dayCutoffMinutes"],
      [{ tz: TZ, dayCutoffMinutes: 721 }, "dayCutoffMinutes"],
      [{ tz: TZ, dayCutoffMinutes: 300.5 }, "dayCutoffMinutes"],
      [{ tz: TZ }, "dayCutoffMinutes"],
    ];
    for (const [body, field] of cases) {
      const answer = await call("PUT", "/api/settings", { body });
      expect(answer.status, JSON.stringify(body)).toBe(400);
      expect(await answer.json()).toEqual({ error: "invalid_request", field });
    }
  });
});

describe("unexpected failures", () => {
  it("answer a bare 500 without the error's message", async () => {
    const repo = new MemoryEntryRepo();
    repo.getSettings = () => Promise.reject(new Error("secret row contents"));
    const answer = await setup(repo).call("GET", "/api/settings");
    expect(answer.status).toBe(500);
    expect(await answer.text()).toBe('{"error":"internal"}');
  });
});

describe("the dev guard (unit: src/worker/auth.ts; removed in ticket 6)", () => {
  const request = (host: string) => new Request(`http://${host}/api/settings`);

  it("is on only with ANKR_DEV_AUTH=on and a localhost request", () => {
    expect(devGuardEnabled("on", request("localhost:8787"))).toBe(true);
    expect(devGuardEnabled("on", request("127.0.0.1:8787"))).toBe(true);
    expect(devGuardEnabled("on", request("ankr.didi.build"))).toBe(false);
    expect(devGuardEnabled(undefined, request("localhost:8787"))).toBe(false);
    expect(devGuardEnabled("true", request("localhost:8787"))).toBe(false);
  });

  it("signs in the fixed dev user, preparing its row once", async () => {
    let prepared = 0;
    const guard = devGuard(async () => {
      prepared += 1;
    });
    expect(await guard.userIdFor(request("localhost"))).toBe(DEV_USER_ID);
    expect(await guard.userIdFor(request("localhost"))).toBe(DEV_USER_ID);
    expect(prepared).toBe(1);
  });
});
