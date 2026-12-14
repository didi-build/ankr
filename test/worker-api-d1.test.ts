// Seam: the deployed wiring on D1 (integration: src/worker/index.ts's fetch handler, with a local
// D1 database from Wrangler as `DB`, every migration applied). A session row made by sign-in lets
// the data routes store and read an entry for its user; the same cookie after the session expires,
// or with a changed value, answers 401. Handler behaviour in detail is in test/worker-api.test.ts
// and test/worker-auth.test.ts (unit, memory adapters).
import { randomUUID } from "node:crypto";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

import { D1AuthStore } from "../src/adapters/d1/auth-store.ts";
import worker from "../src/worker/index.ts";
import { SESSION_COOKIE, startSession } from "../src/worker/session.ts";
import { openLocalD1, type LocalD1 } from "./d1-local.ts";

let local: LocalD1;

beforeAll(async () => {
  local = await openLocalD1();
}, 60_000);

afterAll(async () => {
  await local?.dispose();
});

/** Makes a user and a session on D1 as sign-in does, and answers the cookie header for it. */
async function signedIn(now: number): Promise<string> {
  const store = new D1AuthStore(local.db);
  const user = await store.signInWithGoogle({
    id: randomUUID(),
    googleSub: `sub-${randomUUID()}`,
    email: "someone@example.test",
    createdAt: now,
  });
  const setCookie = await startSession(store, user.id, now);
  return setCookie.split(";")[0]!;
}

describe("the data routes on local D1, signed in by a session cookie", () => {
  it("stores an entry once for the session's user and answers it in its day", async () => {
    const cookie = await signedIn(Date.now());
    const env = { DB: local.db };
    const id = randomUUID();
    const put = () =>
      worker.fetch(
        new Request(`https://ankr.didi.build/api/entries/${id}`, {
          method: "PUT",
          headers: { cookie },
          body: JSON.stringify({
            startedAt: Date.parse("2026-12-14T17:10:00Z"),
            tz: "America/Toronto",
          }),
        }),
        env,
      );
    expect((await put()).status).toBe(201);
    expect((await put()).status).toBe(200);

    const day = await (
      await worker.fetch(
        new Request("https://ankr.didi.build/api/days/2026-12-14", {
          headers: { cookie },
        }),
        env,
      )
    ).json();
    expect(day.entries).toHaveLength(1);
    expect(day.entries[0]).toMatchObject({ id, name: "Lunch", gapMs: null });
  });

  it("answers 401 for an expired session and for a cookie whose value was changed", async () => {
    const env = { DB: local.db };
    const expired = await signedIn(Date.now() - 31 * 24 * 60 * 60 * 1000);
    const fresh = await signedIn(Date.now());
    for (const cookie of [expired, `${fresh}x`, `${SESSION_COOKIE}=`]) {
      const answer = await worker.fetch(
        new Request("https://ankr.didi.build/api/settings", { headers: { cookie } }),
        env,
      );
      expect(answer.status, cookie).toBe(401);
    }
  });
});
