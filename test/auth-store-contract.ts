// The behaviour every `AuthStore` adapter must have (src/core/ports.ts). Not a test file itself:
// test/auth-store-memory.test.ts (unit) and test/auth-store-d1.test.ts (integration, local D1) each
// run it against their adapter, so the memory fake used by the sign-in handler tests can't drift
// from D1.
//
// It covers the Google upsert (same account, same user), passkeys, sessions, and that writes for
// one user never touch another's rows (ADR 0013).
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { UserMismatchError, type AuthStore } from "../src/core/ports.ts";
import type { Passkey, Session, User } from "../src/core/types.ts";

const T0 = Date.parse("2026-12-14T14:30:00Z");
const DAY = 24 * 60 * 60 * 1000;

export function userFor(overrides: Partial<User> = {}): User {
  const id = randomUUID();
  return {
    id,
    googleSub: `sub-${id}`,
    email: `${id}@example.test`,
    createdAt: T0,
    name: null,
    pictureUrl: null,
    ...overrides,
  };
}

export function passkeyFor(userId: string, overrides: Partial<Passkey> = {}): Passkey {
  return {
    credentialId: randomUUID(),
    userId,
    publicKey: "pQECAyYgASFYIA",
    signCount: 0,
    transports: ["internal", "hybrid"],
    createdAt: T0,
    lastUsedAt: null,
    ...overrides,
  };
}

export function sessionFor(userId: string, overrides: Partial<Session> = {}): Session {
  return {
    idHash: randomUUID().replaceAll("-", ""),
    userId,
    expiresAt: T0 + 30 * DAY,
    createdAt: T0,
    ...overrides,
  };
}

export function authStoreContract(name: string, makeStore: () => Promise<AuthStore>) {
  describe(`AuthStore contract: ${name}`, () => {
    describe("users", () => {
      it("makes a user at the first Google sign-in and finds it by id", async () => {
        const store = await makeStore();
        const user = userFor();
        expect(await store.signInWithGoogle(user)).toEqual(user);
        expect(await store.getUser(user.id)).toEqual(user);
        expect(await store.getUser(randomUUID())).toBeNull();
      });

      it("keeps the same user for the same Google account, with the email Google reports now", async () => {
        const store = await makeStore();
        const first = await store.signInWithGoogle(
          userFor({ googleSub: `g-${randomUUID()}` }),
        );
        const again = await store.signInWithGoogle(
          userFor({
            googleSub: first.googleSub,
            email: "new@example.test",
            createdAt: T0 + DAY,
          }),
        );
        expect(again).toEqual({ ...first, email: "new@example.test" });
        expect(await store.getUser(first.id)).toEqual(again);
      });

      it("keeps the stored name and photo when a sign-in doesn't carry them", async () => {
        const store = await makeStore();
        const first = await store.signInWithGoogle(
          userFor({
            name: "Didi",
            pictureUrl: "https://lh3.googleusercontent.com/a/me",
          }),
        );
        const again = await store.signInWithGoogle(
          userFor({ googleSub: first.googleSub, email: first.email }),
        );
        expect(again).toEqual(first);
        const renamed = await store.signInWithGoogle(
          userFor({ googleSub: first.googleSub, email: first.email, name: "D" }),
        );
        expect(renamed.name).toBe("D");
      });
    });

    describe("passkeys", () => {
      it("stores a passkey once and finds it by credential id and by user", async () => {
        const store = await makeStore();
        const user = await store.signInWithGoogle(userFor());
        const passkey = passkeyFor(user.id);
        expect(await store.addPasskey(user.id, passkey)).toEqual({ created: true });
        expect(await store.addPasskey(user.id, passkey)).toEqual({ created: false });
        expect(await store.findPasskey(passkey.credentialId)).toEqual(passkey);
        expect(await store.listPasskeys(user.id)).toEqual([passkey]);
        expect(await store.findPasskey(randomUUID())).toBeNull();
      });

      it("keeps an empty transports list as empty", async () => {
        const store = await makeStore();
        const user = await store.signInWithGoogle(userFor());
        const passkey = passkeyFor(user.id, { transports: [] });
        await store.addPasskey(user.id, passkey);
        expect((await store.findPasskey(passkey.credentialId))?.transports).toEqual([]);
      });

      it("records a sign-in's counter and time, only for the passkey's own user", async () => {
        const store = await makeStore();
        const alice = await store.signInWithGoogle(userFor());
        const bob = await store.signInWithGoogle(userFor());
        const passkey = passkeyFor(alice.id);
        await store.addPasskey(alice.id, passkey);
        await store.touchPasskey(bob.id, passkey.credentialId, 99, T0 + DAY);
        expect(await store.findPasskey(passkey.credentialId)).toEqual(passkey);
        await store.touchPasskey(alice.id, passkey.credentialId, 3, T0 + DAY);
        expect(await store.findPasskey(passkey.credentialId)).toEqual({
          ...passkey,
          signCount: 3,
          lastUsedAt: T0 + DAY,
        });
      });

      it("refuses a passkey whose record names another user, and lists only the caller's", async () => {
        const store = await makeStore();
        const alice = await store.signInWithGoogle(userFor());
        const bob = await store.signInWithGoogle(userFor());
        await expect(store.addPasskey(bob.id, passkeyFor(alice.id))).rejects.toThrow(
          UserMismatchError,
        );
        await store.addPasskey(alice.id, passkeyFor(alice.id));
        expect(await store.listPasskeys(bob.id)).toEqual([]);
      });
    });

    describe("sessions", () => {
      it("stores a session by its hash, extends it and deletes it", async () => {
        const store = await makeStore();
        const user = await store.signInWithGoogle(userFor());
        const session = sessionFor(user.id);
        await store.createSession(user.id, session);
        expect(await store.findSession(session.idHash)).toEqual(session);
        await store.extendSession(user.id, session.idHash, T0 + 40 * DAY);
        expect((await store.findSession(session.idHash))?.expiresAt).toBe(
          T0 + 40 * DAY,
        );
        await store.deleteSession(user.id, session.idHash);
        expect(await store.findSession(session.idHash)).toBeNull();
      });

      it("never extends or deletes another user's session", async () => {
        const store = await makeStore();
        const alice = await store.signInWithGoogle(userFor());
        const bob = await store.signInWithGoogle(userFor());
        const session = sessionFor(alice.id);
        await store.createSession(alice.id, session);
        await store.extendSession(bob.id, session.idHash, T0 + 90 * DAY);
        await store.deleteSession(bob.id, session.idHash);
        expect(await store.findSession(session.idHash)).toEqual(session);
        await expect(store.createSession(bob.id, sessionFor(alice.id))).rejects.toThrow(
          UserMismatchError,
        );
      });

      it("purges sessions that have ended, for every user, and keeps live ones", async () => {
        const store = await makeStore();
        const alice = await store.signInWithGoogle(userFor());
        const bob = await store.signInWithGoogle(userFor());
        const ended = sessionFor(alice.id, { expiresAt: T0 - 2 * DAY });
        const endedBob = sessionFor(bob.id, { expiresAt: T0 - 3 * DAY });
        const live = sessionFor(alice.id);
        for (const s of [ended, endedBob, live]) await store.createSession(s.userId, s);
        expect(await store.purgeExpiredSessions(T0 - DAY)).toBeGreaterThanOrEqual(2);
        expect(await store.findSession(ended.idHash)).toBeNull();
        expect(await store.findSession(endedBob.idHash)).toBeNull();
        expect(await store.findSession(live.idHash)).toEqual(live);
      });
    });

    describe("deleting a user (Delete account)", () => {
      it("removes the user, their passkeys and sessions, and no one else's", async () => {
        const store = await makeStore();
        const alice = await store.signInWithGoogle(userFor());
        const bob = await store.signInWithGoogle(userFor());
        const [aliceKey, bobKey] = [passkeyFor(alice.id), passkeyFor(bob.id)];
        const [aliceSession, bobSession] = [sessionFor(alice.id), sessionFor(bob.id)];
        await store.addPasskey(alice.id, aliceKey);
        await store.addPasskey(bob.id, bobKey);
        await store.createSession(alice.id, aliceSession);
        await store.createSession(bob.id, bobSession);

        await store.deleteUser(alice.id);

        expect(await store.getUser(alice.id)).toBeNull();
        expect(await store.listPasskeys(alice.id)).toEqual([]);
        expect(await store.findPasskey(aliceKey.credentialId)).toBeNull();
        expect(await store.findSession(aliceSession.idHash)).toBeNull();
        expect(await store.getUser(bob.id)).toEqual(bob);
        expect(await store.findPasskey(bobKey.credentialId)).toEqual(bobKey);
        expect(await store.findSession(bobSession.idHash)).toEqual(bobSession);
      });
    });
  });
}
