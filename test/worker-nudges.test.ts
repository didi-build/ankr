// Seam: unit, the Android app's nudge routes (src/worker/nudges.ts, ADR 0025) on the in-memory
// EntryRepo and AuthStore, which pass the same contracts as D1. The session cookie is stood in for
// by a header; the app key is the real Bearer check. The rules are tested in core-nudges.test.ts.
import { describe, expect, it } from "vitest";

import { MemoryAuthStore } from "../src/adapters/memory/auth-store.ts";
import { MemoryEntryRepo } from "../src/adapters/memory/entry-repo.ts";
import { alertsView, DEFAULT_ALERTS } from "../src/core/alerts.ts";
import { DEFAULT_ROUTINES } from "../src/core/routines.ts";
import type { Authenticator } from "../src/worker/auth.ts";
import { sha256Hex } from "../src/worker/crypto.ts";
import { createNudgeRoutes, nudgeKeyHash, safeNext } from "../src/worker/nudges.ts";
import { SESSION_TTL_MS } from "../src/worker/session.ts";
import { userFor } from "./auth-store-contract.ts";
import { entryFor } from "./entry-repo-contract.ts";

const TZ = "America/Toronto";
/** A Toronto local time in December (UTC-5). */
const at = (local: string) => Date.parse(`${local}-05:00`);
const KEY = "k".repeat(43);
const OTHER_KEY = "o".repeat(43);
const headerAuth: Authenticator = {
  userIdFor: async (request) => request.headers.get("x-test-user"),
};

async function setup(start = at("2026-12-14T10:00")) {
  let now = start;
  const repo = new MemoryEntryRepo();
  const store = new MemoryAuthStore();
  const alice = await store.signInWithGoogle(userFor());
  const bob = await store.signInWithGoogle(userFor());
  const routes = createNudgeRoutes({
    repo,
    store,
    clock: { now: () => now },
    auth: headerAuth,
  });
  const connect = (user: string | null, { key = KEY, next = "/?android=14" } = {}) =>
    routes(
      new Request(
        `https://ankr.didi.build/api/nudges/connect?key=${key}&next=${encodeURIComponent(next)}`,
        {
          headers: user ? { "x-test-user": user } : {},
        },
      ),
    );
  /** Connects the key for `user` the way the app's launch does. */
  const register = (user: string) => connect(user);
  const list = (key: string | null = KEY, query = `?tz=${TZ}`) =>
    routes(
      new Request(`https://ankr.didi.build/api/nudges${query}`, {
        headers: key ? { authorization: `Bearer ${key}` } : {},
      }),
    );
  return {
    repo,
    store,
    alice,
    bob,
    routes,
    connect,
    register,
    list,
    setNow: (t: number) => (now = t),
  };
}

describe("connecting the app's key", () => {
  it("redirects to where the app was going, connected or not", async () => {
    const { alice, connect } = await setup();
    for (const answer of [await connect(alice.id), await connect(null)]) {
      expect(answer.status).toBe(302);
      expect(answer.headers.get("location")).toBe("/?android=14");
      expect(answer.headers.get("cache-control")).toBe("no-store");
    }
  });

  it("only ever redirects within the site", () => {
    expect(safeNext("/add?android=14")).toBe("/add?android=14");
    for (const bad of [
      null,
      "https://evil.example",
      "//evil.example",
      "/\\evil.example",
    ])
      expect(safeNext(bad)).toBe("/");
  });

  it("registers on the Android app's launch, whatever Chrome says about where it came from", async () => {
    const { alice, store, routes } = await setup();
    await routes(
      new Request(`https://ankr.didi.build/api/nudges/connect?key=${KEY}&next=/`, {
        headers: { "x-test-user": alice.id, "sec-fetch-site": "cross-site" },
      }),
    );
    expect(await store.findSession(await nudgeKeyHash(KEY))).not.toBeNull();
  });

  it("stores only a hash that no session cookie can match", async () => {
    const { alice, store, connect } = await setup();
    await connect(alice.id);
    expect(await store.findSession(await nudgeKeyHash(KEY))).not.toBeNull();
    expect(await store.findSession(await sha256Hex(KEY))).toBeNull();
  });

  it("registers nothing when signed out, or for a malformed key", async () => {
    const { alice, store, connect } = await setup();
    await connect(null);
    await connect(alice.id, { key: "short" });
    expect(await store.findSession(await nudgeKeyHash(KEY))).toBeNull();
  });

  it("never moves a key that already reads someone else's nudges", async () => {
    const { alice, bob, store, connect } = await setup();
    await connect(alice.id);
    await connect(bob.id);
    expect((await store.findSession(await nudgeKeyHash(KEY)))?.userId).toBe(alice.id);
  });
});

describe("the nudge list", () => {
  it("answers 401 without a key, or with one never registered", async () => {
    const { list } = await setup();
    expect((await list(null)).status).toBe(401);
    expect((await list(OTHER_KEY)).status).toBe(401);
  });

  it("lists the rest of the key owner's day, and tomorrow's morning nudge", async () => {
    const { alice, bob, repo, register, list } = await setup();
    await repo.putEntry(
      alice.id,
      entryFor(alice.id, {
        id: "e0",
        startedAt: at("2026-12-14T09:40"),
        day: "2026-12-14",
      }),
    );
    // Bob's later log moves nothing of Alice's.
    await repo.putEntry(
      bob.id,
      entryFor(bob.id, { startedAt: at("2026-12-14T09:55"), day: "2026-12-14" }),
    );
    await register(alice.id);
    const answer = await list();
    expect(answer.status).toBe(200);
    expect(answer.headers.get("cache-control")).toBe("no-store");
    const body = (await answer.json()) as {
      type: string;
      version: number;
      nudges: { id: string; at: number }[];
      tomorrowMorning: { id: string; at: number };
      logs: number[];
    };
    expect(body.type).toBe("ankr.nudges");
    // Only Alice's logs: the knots on the banner's rope.
    expect(body.logs).toEqual([at("2026-12-14T09:40")]);
    expect(body.version).toBe(1);
    expect(body.nudges[0]).toMatchObject({
      id: "2026-12-14:window:e0",
      at: at("2026-12-14T12:40"),
    });
    expect(body.tomorrowMorning).toMatchObject({
      id: "2026-12-15:morning",
      at: at("2026-12-15T09:30"),
    });
  });

  it("keeps the day's past nudges, so the list only changes when the plan does", async () => {
    const { alice, repo, register, list, setNow } = await setup();
    await repo.putEntry(
      alice.id,
      entryFor(alice.id, {
        id: "e0",
        startedAt: at("2026-12-14T09:40"),
        day: "2026-12-14",
      }),
    );
    await register(alice.id);
    const before = await (await list()).json();
    setNow(at("2026-12-14T13:00"));
    expect(await (await list()).json()).toEqual(before);
  });

  it("applies Settings › Nudges and sends them as `alerts` (ADR 0027)", async () => {
    const { alice, repo, register, list } = await setup();
    await repo.putEntry(
      alice.id,
      entryFor(alice.id, {
        id: "e0",
        startedAt: at("2026-12-14T09:40"),
        day: "2026-12-14",
      }),
    );
    await register(alice.id);
    const before = (await (await list()).json()) as { alerts: unknown };
    expect(before.alerts).toEqual(alertsView(DEFAULT_ALERTS));

    const sooner = {
      ...DEFAULT_ALERTS,
      nudgeAfterMinutes: 120,
      softReminderMinutes: 180,
    };
    await repo.putAlerts(alice.id, sooner, at("2026-12-14T10:00"));
    const body = (await (await list()).json()) as {
      nudges: { id: string; at: number }[];
      alerts: unknown;
    };
    expect(body.nudges.slice(0, 2)).toMatchObject([
      { id: "2026-12-14:window:e0", at: at("2026-12-14T11:40") },
      { id: "2026-12-14:follow-up:e0", at: at("2026-12-14T12:40") },
    ]);
    expect(body.alerts).toEqual(alertsView(sooner));
  });

  it("sends no nudges for the day while Nudges is off, but keeps the channels' own values", async () => {
    const { alice, repo, register, list } = await setup();
    await repo.putEntry(
      alice.id,
      entryFor(alice.id, {
        id: "e0",
        startedAt: at("2026-12-14T09:40"),
        day: "2026-12-14",
      }),
    );
    await register(alice.id);
    await repo.putAlerts(alice.id, { ...DEFAULT_ALERTS, nudgesOn: false }, 0);
    const body = (await (await list()).json()) as {
      nudges: unknown[];
      alerts: { nudgesOn: boolean; alarms: { on: boolean } };
    };
    expect(body.nudges).toEqual([]);
    expect(body.alerts.nudgesOn).toBe(false);
    expect(body.alerts.alarms.on).toBe(true);
  });

  it("sends no nudges while My rhythm's Pause all alerts is on (ADR 0032)", async () => {
    const { alice, repo, register, list } = await setup();
    await repo.putEntry(
      alice.id,
      entryFor(alice.id, {
        id: "e0",
        startedAt: at("2026-12-14T09:40"),
        day: "2026-12-14",
      }),
    );
    await register(alice.id);
    const before = (await (await list()).json()) as { nudges: unknown[] };
    expect(before.nudges.length).toBeGreaterThan(0);
    await repo.putRoutines(alice.id, { ...DEFAULT_ROUTINES, paused: true }, 0);
    const body = (await (await list()).json()) as {
      nudges: unknown[];
      alerts: { nudgesOn: boolean };
    };
    expect(body.nudges).toEqual([]);
    expect(body.alerts.nudgesOn).toBe(true);
  });

  it("uses the time zone saved in Settings over the phone's", async () => {
    const { alice, repo, register, list } = await setup(at("2026-12-14T08:00"));
    await repo.putSettings(alice.id, {
      userId: alice.id,
      tz: TZ,
      dayCutoffMinutes: 300,
    });
    await register(alice.id);
    const answer = await list(KEY, "?tz=Asia/Tokyo");
    const body = (await answer.json()) as { nudges: { id: string; at: number }[] };
    expect(body.nudges[0]).toMatchObject({
      id: "2026-12-14:morning",
      at: at("2026-12-14T09:30"),
    });
  });

  it("waits for the wake alarm in My rhythm (ADR 0053)", async () => {
    const { alice, repo, register, list } = await setup(at("2026-12-14T08:00"));
    await register(alice.id);
    const wake = { ...DEFAULT_ROUTINES.wake, on: true, minutes: 10 * 60 };
    await repo.putRoutines(alice.id, { ...DEFAULT_ROUTINES, wake }, 0);
    const body = (await (await list()).json()) as { nudges: { at: number }[] };
    expect(body.nudges[0]!.at).toBe(at("2026-12-14T10:30"));
  });

  it("needs a time zone from somewhere", async () => {
    const { alice, register, list } = await setup();
    await register(alice.id);
    expect((await list(KEY, "")).status).toBe(400);
    expect((await list(KEY, "?tz=Mars/Olympus")).status).toBe(400);
  });

  it("stops working 30 days after the key was last used", async () => {
    const { alice, register, list, setNow } = await setup();
    await register(alice.id);
    setNow(at("2026-12-14T10:00") + SESSION_TTL_MS + 1);
    expect((await list()).status).toBe(401);
  });

  it("stays alive while the app keeps fetching", async () => {
    const { alice, register, list, setNow } = await setup();
    await register(alice.id);
    setNow(at("2026-12-14T10:00") + SESSION_TTL_MS - 1000);
    expect((await list()).status).toBe(200);
    setNow(at("2026-12-14T10:00") + SESSION_TTL_MS + 1000);
    expect((await list()).status).toBe(200);
  });

  it("answers 405 for another method", async () => {
    const { routes } = await setup();
    const answer = await routes(
      new Request("https://ankr.didi.build/api/nudges", { method: "DELETE" }),
    );
    expect(answer.status).toBe(405);
    expect(answer.headers.get("allow")).toBe("GET");
  });
});
