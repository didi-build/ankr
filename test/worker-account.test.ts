// Seam: unit, the account routes of src/worker/account.ts (Export and Delete account, ADR 0020) on
// the in-memory EntryRepo, PhotoStore and AuthStore, which pass the same contracts as D1 and R2.
// The export zip is read back with test/zip-reader.ts.
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { MemoryAuthStore } from "../src/adapters/memory/auth-store.ts";
import { MemoryEntryRepo } from "../src/adapters/memory/entry-repo.ts";
import { MemoryPhotoStore } from "../src/adapters/memory/photo-store.ts";
import { photoKey } from "../src/core/ports.ts";
import { createAccountRoutes } from "../src/worker/account.ts";
import type { Authenticator } from "../src/worker/auth.ts";
import { SESSION_TTL_MS, startSession } from "../src/worker/session.ts";
import { entryFor, photoFor } from "./entry-repo-contract.ts";
import { passkeyFor, sessionFor, userFor } from "./auth-store-contract.ts";
import { readZip } from "./zip-reader.ts";

const NOW = Date.parse("2026-12-15T12:00:00Z");
const headerAuth: Authenticator = {
  userIdFor: async (request) => request.headers.get("x-test-user"),
};

async function setup() {
  const repo = new MemoryEntryRepo();
  const photos = new MemoryPhotoStore();
  const store = new MemoryAuthStore();
  const alice = await store.signInWithGoogle(userFor());
  const bob = await store.signInWithGoogle(userFor());
  const routes = createAccountRoutes({
    repo,
    photos,
    store,
    clock: { now: () => NOW },
    auth: headerAuth,
  });
  const call = (method: string, path: string, user: string | null, body?: unknown) =>
    routes(
      new Request(`https://ankr.didi.build${path}`, {
        method,
        headers: {
          ...(user ? { "x-test-user": user } : {}),
          ...(body === undefined ? {} : { "content-type": "application/json" }),
        },
        body: body === undefined ? undefined : JSON.stringify(body),
      }),
    );
  /** An entry with two uploaded photos and one still waiting, a closed day and settings. */
  const seed = async (userId: string) => {
    const entry = entryFor(userId, { note: "soup by the window" });
    await repo.putEntry(userId, entry);
    const uploaded = [0, 1].map((position) =>
      photoFor(userId, entry.id, { position, uploadedAt: NOW - 1000 }),
    );
    const waiting = photoFor(userId, entry.id, { position: 2 });
    for (const p of [...uploaded, waiting]) await repo.putPhoto(userId, p);
    const bytes = uploaded.map(
      (_, i) => new Uint8Array([0xff, 0xd8, i, i, 0xff, 0xd9]),
    );
    for (const [i, p] of uploaded.entries())
      await photos.put(p.r2Key, bytes[i]!, "image/jpeg");
    await repo.closeDay(userId, {
      userId,
      day: entry.day,
      closedAt: NOW,
      closedBy: "bed",
    });
    await repo.putSettings(userId, {
      userId,
      tz: "America/Toronto",
      dayCutoffMinutes: 300,
    });
    await store.addPasskey(userId, passkeyFor(userId));
    await store.createSession(userId, sessionFor(userId));
    return { entry, uploaded, waiting, bytes };
  };
  return { repo, photos, store, alice, bob, call, seed };
}

describe("account routes: who and how", () => {
  it("answers 401 with no user, 405 with Allow for a wrong method, 404 for other paths", async () => {
    const { call, alice } = await setup();
    expect((await call("GET", "/api/account/export", null)).status).toBe(401);
    expect((await call("DELETE", "/api/account", null, { confirm: true })).status).toBe(
      401,
    );
    const wrong = await call("POST", "/api/account/export", alice.id);
    expect(wrong.status).toBe(405);
    expect(wrong.headers.get("allow")).toBe("GET");
    expect((await call("PUT", "/api/account", alice.id)).headers.get("allow")).toBe(
      "GET, DELETE",
    );
    expect((await call("GET", "/api/account/other", alice.id)).status).toBe(404);
  });
});

describe("GET /api/account/export", () => {
  it("answers a zip download of the user's data and uploaded photos only", async () => {
    const { call, alice, bob, seed } = await setup();
    const { entry, uploaded, bytes } = await seed(alice.id);
    await seed(bob.id);

    const answer = await call("GET", "/api/account/export", alice.id);
    expect(answer.status).toBe(200);
    expect(answer.headers.get("content-type")).toBe("application/zip");
    expect(answer.headers.get("content-disposition")).toBe(
      'attachment; filename="ankr-export-2026-12-15.zip"',
    );
    expect(answer.headers.get("cache-control")).toBe("no-store");

    const files = readZip(new Uint8Array(await answer.arrayBuffer()));
    const paths = uploaded.map(
      (p) => `photos/${entry.day}/${entry.id}-${p.position + 1}.jpg`,
    );
    expect(files.map((f) => f.name)).toEqual(["README.txt", "data.json", ...paths]);
    expect([...files[2]!.bytes]).toEqual([...bytes[0]!]);
    expect([...files[3]!.bytes]).toEqual([...bytes[1]!]);

    const raw = new TextDecoder().decode(files[1]!.bytes);
    const data = JSON.parse(raw);
    expect(data.account).toEqual({
      email: alice.email,
      createdAt: alice.createdAt,
      name: null,
      pictureUrl: null,
    });
    expect(data.settings).toEqual({ tz: "America/Toronto", dayCutoffMinutes: 300 });
    expect(data.entries).toHaveLength(1);
    expect(data.entries[0].note).toBe("soup by the window");
    expect(data.entries[0].photos.map((p: { file: string | null }) => p.file)).toEqual([
      ...paths,
      null,
    ]);
    expect(data.closedDays).toHaveLength(1);
    expect(data.passkeys).toHaveLength(1);
    // No storage keys, hashes, public keys or other users' rows.
    expect(raw).not.toContain("users/");
    expect(raw).not.toContain("publicKey");
    expect(raw).not.toContain(bob.id);
    expect(raw).not.toContain(bob.email);
  });

  it("leaves out a photo whose file has gone, and still finishes the zip", async () => {
    const { call, alice, photos, seed } = await setup();
    const { uploaded } = await seed(alice.id);
    await photos.delete(uploaded[0]!.r2Key);
    const files = readZip(
      new Uint8Array(
        await (await call("GET", "/api/account/export", alice.id)).arrayBuffer(),
      ),
    );
    expect(files).toHaveLength(3);
  });
});

describe("DELETE /api/account", () => {
  it("asks for confirmation and changes nothing without it", async () => {
    const { call, alice, repo, seed } = await setup();
    await seed(alice.id);
    const answer = await call("DELETE", "/api/account", alice.id, { confirm: "yes" });
    expect(answer.status).toBe(400);
    expect(await answer.json()).toEqual({ error: "invalid_request", field: "confirm" });
    expect(await repo.listAllEntries(alice.id)).toHaveLength(1);
  });

  it("removes every file, row, passkey and session of the user's, clears the cookie, and keeps Bob's", async () => {
    const { call, alice, bob, repo, photos, store, seed } = await setup();
    await seed(alice.id);
    const bobs = await seed(bob.id);
    // A file with no row (an upload whose row was lost) goes too: Delete lists the prefix.
    await photos.put(
      photoKey(alice.id, randomUUID(), randomUUID()),
      new Uint8Array([1]),
      "image/jpeg",
    );

    const answer = await call("DELETE", "/api/account", alice.id, { confirm: true });
    expect(answer.status).toBe(200);
    expect(await answer.json()).toEqual({ deleted: true });
    expect(answer.headers.get("set-cookie")).toMatch(
      /^__Host-ankr_session=; .*Max-Age=0/,
    );

    expect(photos.keys().some((k) => k.includes(alice.id))).toBe(false);
    expect(await repo.listAllEntries(alice.id)).toEqual([]);
    expect(await repo.getSettings(alice.id)).toBeNull();
    expect(await store.getUser(alice.id)).toBeNull();
    expect(await store.listPasskeys(alice.id)).toEqual([]);

    expect(photos.keys().filter((k) => k.includes(bob.id))).toHaveLength(2);
    expect(await repo.listAllEntries(bob.id)).toEqual([bobs.entry]);
    expect(await store.getUser(bob.id)).toEqual(bob);
  });
});

describe("the retention purge at sign-in (ADR 0020)", () => {
  it("removes ended sessions, anyone's, when a session starts", async () => {
    const store = new MemoryAuthStore();
    const alice = await store.signInWithGoogle(userFor());
    const bob = await store.signInWithGoogle(userFor());
    const ended = sessionFor(bob.id, { expiresAt: NOW - 1 });
    const live = sessionFor(bob.id, { expiresAt: NOW + SESSION_TTL_MS });
    await store.createSession(bob.id, ended);
    await store.createSession(bob.id, live);
    await startSession(store, alice.id, NOW);
    expect(await store.findSession(ended.idHash)).toBeNull();
    expect(await store.findSession(live.idHash)).toEqual(live);
  });
});
