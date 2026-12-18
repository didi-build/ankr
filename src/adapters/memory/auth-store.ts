// `AuthStore` in memory (ADR 0012). Used by the sign-in handler tests. It passes the same contract
// tests as the D1 adapter (test/auth-store-contract.ts), so code tested against it behaves the same
// on D1. Like the memory EntryRepo, it keeps copies, never the caller's objects.

import { assertOwnedBy, type AuthStore } from "../../core/ports.ts";
import type { Passkey, Session, User } from "../../core/types.ts";

export class MemoryAuthStore implements AuthStore {
  readonly #users = new Map<string, User>();
  readonly #passkeys = new Map<string, Passkey>();
  readonly #sessions = new Map<string, Session>();

  async signInWithGoogle(newUser: User): Promise<User> {
    const existing = [...this.#users.values()].find(
      (user) => user.googleSub === newUser.googleSub,
    );
    const user = existing
      ? {
          ...existing,
          email: newUser.email,
          name: newUser.name ?? existing.name,
          pictureUrl: newUser.pictureUrl ?? existing.pictureUrl,
        }
      : { ...newUser };
    this.#users.set(user.id, user);
    return { ...user };
  }

  async getUser(userId: string): Promise<User | null> {
    const user = this.#users.get(userId);
    return user ? { ...user } : null;
  }

  async addPasskey(userId: string, passkey: Passkey): Promise<{ created: boolean }> {
    assertOwnedBy(userId, passkey);
    if (this.#passkeys.has(passkey.credentialId)) return { created: false };
    this.#passkeys.set(passkey.credentialId, copyPasskey(passkey));
    return { created: true };
  }

  async listPasskeys(userId: string): Promise<Passkey[]> {
    return [...this.#passkeys.values()]
      .filter((passkey) => passkey.userId === userId)
      .sort((a, b) => a.createdAt - b.createdAt)
      .map(copyPasskey);
  }

  async findPasskey(credentialId: string): Promise<Passkey | null> {
    const passkey = this.#passkeys.get(credentialId);
    return passkey ? copyPasskey(passkey) : null;
  }

  async touchPasskey(
    userId: string,
    credentialId: string,
    signCount: number,
    usedAt: number,
  ): Promise<void> {
    const passkey = this.#passkeys.get(credentialId);
    if (!passkey || passkey.userId !== userId) return;
    passkey.signCount = signCount;
    passkey.lastUsedAt = usedAt;
  }

  async createSession(userId: string, session: Session): Promise<void> {
    assertOwnedBy(userId, session);
    this.#sessions.set(session.idHash, { ...session });
  }

  async findSession(idHash: string): Promise<Session | null> {
    const session = this.#sessions.get(idHash);
    return session ? { ...session } : null;
  }

  async extendSession(
    userId: string,
    idHash: string,
    expiresAt: number,
  ): Promise<void> {
    const session = this.#sessions.get(idHash);
    if (session && session.userId === userId) session.expiresAt = expiresAt;
  }

  async deleteSession(userId: string, idHash: string): Promise<void> {
    if (this.#sessions.get(idHash)?.userId === userId) this.#sessions.delete(idHash);
  }

  async deleteUser(userId: string): Promise<void> {
    for (const [id, passkey] of this.#passkeys) {
      if (passkey.userId === userId) this.#passkeys.delete(id);
    }
    for (const [hash, session] of this.#sessions) {
      if (session.userId === userId) this.#sessions.delete(hash);
    }
    this.#users.delete(userId);
  }

  async purgeExpiredSessions(now: number): Promise<number> {
    let gone = 0;
    for (const [hash, session] of this.#sessions) {
      if (session.expiresAt <= now) {
        this.#sessions.delete(hash);
        gone++;
      }
    }
    return gone;
  }
}

function copyPasskey(passkey: Passkey): Passkey {
  return { ...passkey, transports: [...passkey.transports] };
}
