// Seam: unit, the Android app's nudge routes (src/worker/nudges.ts, ADR 0025) on the in-memory
// EntryRepo and AuthStore, which pass the same contracts as D1. The session cookie is stood in for
// by a header; the app key is the real Bearer check. The rules are tested in core-nudges.test.ts.
import { describe, expect, it } from "vitest";

import { MemoryAuthStore } from "../src/adapters/memory/auth-store.ts";
import { MemoryEntryRepo } from "../src/adapters/memory/entry-repo.ts";
import type { Authenticator } from "../src/worker/auth.ts";
import { sha256Hex } from "../src/worker/crypto.ts";
import { createNudgeRoutes, nudgeKeyHash } from "../src/worker/nudges.ts";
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
  const register = (user: string | null, key: unknown = KEY) =>
    routes(
      new Request("https://ankr.didi.build/api/nudges/keys", {
        method: "POST",
        headers: {
          "content-type": "application/json",
          ...(user ? { "x-test-user": user } : {}),
        },
        body: JSON.stringify({ key }),
      }),
    );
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
    register,
    list,
    setNow: (t: number) => (now = t),
  };
}

describe("registering the app's key", () => {
  it("needs the signed-in page", async () => {
    const { register } = await setup();
    expect((await register(null)).status).toBe(401);
  });

  it("refuses a key that isn't 32 random bytes in base64url", async () => {
    const { alice, register } = await setup();
    expect((await register(alice.id, "short")).status).toBe(400);
    expect((await register(alice.id, 42)).status).toBe(400);
  });

  it("stores only a hash that no session cookie can match", async () => {
    const { alice, store, register } = await setup();
    expect((await register(alice.id)).status).toBe(204);
    expect(await store.findSession(await nudgeKeyHash(KEY))).not.toBeNull();
    expect(await store.findSession(await sha256Hex(KEY))).toBeNull();
  });

  it("is idempotent for the same person, and refuses another person's key", async () => {
    const { alice, bob, register } = await setup();
    expect((await register(alice.id)).status).toBe(204);
    expect((await register(alice.id)).status).toBe(204);
    expect((await register(bob.id)).status).toBe(409);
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
    };
    expect(body.type).toBe("ankr.nudges");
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
