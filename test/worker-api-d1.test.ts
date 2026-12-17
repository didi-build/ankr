// Seam: the deployed wiring on D1 and R2 (integration: src/worker/index.ts's fetch handler, with a
// local D1 database from Wrangler as `DB`, every migration applied, and a local R2 bucket as
// `BUCKET`). A session row made by sign-in lets the data routes store and read an entry and its
// photo for its user; the same cookie after the session expires, or with a changed value, answers
// 401. Handler behaviour in detail is in test/worker-api.test.ts
// and test/worker-auth.test.ts (unit, memory adapters).
import { randomUUID } from "node:crypto";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

import { D1AuthStore } from "../src/adapters/d1/auth-store.ts";
import worker from "../src/worker/index.ts";
import { SESSION_COOKIE, startSession } from "../src/worker/session.ts";
import { openLocalD1, type LocalD1 } from "./d1-local.ts";
import { containsText, fakeJpeg, SECRET } from "./jpeg-fixture.ts";

let local: LocalD1;

beforeAll(async () => {
  local = await openLocalD1();
}, 60_000);

afterAll(async () => {
  await local?.dispose();
});

/** Makes a user on D1 as Google sign-in does. */
async function newUser(now: number): Promise<string> {
  const user = await new D1AuthStore(local.db).signInWithGoogle({
    id: randomUUID(),
    googleSub: `sub-${randomUUID()}`,
    email: "someone@example.test",
    createdAt: now,
    name: null,
    pictureUrl: null,
  });
  return user.id;
}

/** Starts a session for the user, as a sign-in on one device does, and answers its cookie header. */
async function sessionFor(userId: string, now: number): Promise<string> {
  const setCookie = await startSession(new D1AuthStore(local.db), userId, now);
  return setCookie.split(";")[0]!;
}

/** A new user, signed in: the cookie header for their session. */
async function signedIn(now: number): Promise<string> {
  return sessionFor(await newUser(now), now);
}

describe("the data routes on local D1, signed in by a session cookie", () => {
  it("stores an entry once for the session's user and answers it in its day", async () => {
    const cookie = await signedIn(Date.now());
    const env = { DB: local.db, BUCKET: local.bucket };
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

  it("uploads a photo to R2 and serves it back to its owner only, as a second device would", async () => {
    const env = { DB: local.db, BUCKET: local.bucket };
    const userId = await newUser(Date.now());
    const cookie = await sessionFor(userId, Date.now());
    const entryId = randomUUID();
    const photoId = randomUUID();
    const startedAt = Date.parse("2026-12-14T17:10:00Z");
    const send = (path: string, init: RequestInit = {}, as = cookie) =>
      worker.fetch(
        new Request(`https://ankr.didi.build${path}`, {
          ...init,
          headers: { cookie: as, ...(init.headers ?? {}) },
        }),
        env,
      );
    await send(`/api/entries/${entryId}`, {
      method: "PUT",
      body: JSON.stringify({ startedAt, tz: "America/Toronto" }),
    });
    const upload = () =>
      send(`/api/entries/${entryId}/photos/${photoId}?takenAt=${startedAt}`, {
        method: "PUT",
        headers: { "content-type": "image/jpeg" },
        body: fakeJpeg(1600, 1200),
      });
    expect((await upload()).status).toBe(201);
    expect((await upload()).status).toBe(200);

    // Another session of the same user (a second phone) finds it in the day and loads it.
    const secondDevice = await sessionFor(userId, Date.now());
    const day = await (await send("/api/days/2026-12-14", {}, secondDevice)).json();
    expect(day.entries[0].photos).toEqual([
      expect.objectContaining({
        id: photoId,
        width: 1600,
        height: 1200,
        url: `/api/photos/${photoId}`,
      }),
    ]);
    const photo = await send(`/api/photos/${photoId}`, {}, secondDevice);
    expect(photo.status).toBe(200);
    expect(photo.headers.get("content-type")).toBe("image/jpeg");
    const bytes = new Uint8Array(await photo.arrayBuffer());
    expect(bytes.length).toBeGreaterThan(0);
    expect(containsText(bytes, SECRET)).toBe(false);

    const someoneElse = await signedIn(Date.now());
    expect((await send(`/api/photos/${photoId}`, {}, someoneElse)).status).toBe(404);
  });

  it("answers 401 for an expired session and for a cookie whose value was changed", async () => {
    const env = { DB: local.db, BUCKET: local.bucket };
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
