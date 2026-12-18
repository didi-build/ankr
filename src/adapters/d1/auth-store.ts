// `AuthStore` on D1 (ADR 0012; tables `users`, `passkeys` and `sessions` in
// migrations/0001_initial.sql). It passes the same contract tests as the memory adapter
// (test/auth-store-contract.ts).
//
// - Writes and per-user reads filter on `user_id` (ADR 0013). The three sign-in lookups (Google
//   subject, credential id, session hash) are the only reads that start without a user.
// - `sessions` holds only the hash of a cookie value, never the value (ADR 0012, rule 5).
// - `passkeys.transports` is stored as a JSON list.

import { assertOwnedBy, type AuthStore } from "../../core/ports.ts";
import type { Passkey, Session, User } from "../../core/types.ts";
import type { D1Database } from "./d1.ts";

interface UserRow {
  id: string;
  google_sub: string;
  email: string;
  created_at: number;
  name: string | null;
  picture_url: string | null;
}

interface PasskeyRow {
  credential_id: string;
  user_id: string;
  public_key: string;
  sign_count: number;
  transports: string | null;
  created_at: number;
  last_used_at: number | null;
}

interface SessionRow {
  id_hash: string;
  user_id: string;
  expires_at: number;
  created_at: number;
}

const USER_COLUMNS = "id, google_sub, email, created_at, name, picture_url";
const PASSKEY_COLUMNS =
  "credential_id, user_id, public_key, sign_count, transports, created_at, last_used_at";
const SESSION_COLUMNS = "id_hash, user_id, expires_at, created_at";

export class D1AuthStore implements AuthStore {
  readonly #db: D1Database;

  constructor(db: D1Database) {
    this.#db = db;
  }

  async signInWithGoogle(newUser: User): Promise<User> {
    const row = await this.#db
      .prepare(
        `INSERT INTO users (${USER_COLUMNS}) VALUES (?, ?, ?, ?, ?, ?)
         ON CONFLICT (google_sub) DO UPDATE SET
           email = excluded.email,
           name = COALESCE(excluded.name, users.name),
           picture_url = COALESCE(excluded.picture_url, users.picture_url)
         RETURNING ${USER_COLUMNS}`,
      )
      .bind(
        newUser.id,
        newUser.googleSub,
        newUser.email,
        newUser.createdAt,
        newUser.name,
        newUser.pictureUrl,
      )
      .first<UserRow>();
    return toUser(row!);
  }

  async getUser(userId: string): Promise<User | null> {
    const row = await this.#db
      .prepare(`SELECT ${USER_COLUMNS} FROM users WHERE id = ?`)
      .bind(userId)
      .first<UserRow>();
    return row ? toUser(row) : null;
  }

  async addPasskey(userId: string, passkey: Passkey): Promise<{ created: boolean }> {
    assertOwnedBy(userId, passkey);
    const result = await this.#db
      .prepare(
        `INSERT INTO passkeys (${PASSKEY_COLUMNS}) VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT DO NOTHING`,
      )
      .bind(
        passkey.credentialId,
        userId,
        passkey.publicKey,
        passkey.signCount,
        JSON.stringify(passkey.transports),
        passkey.createdAt,
        passkey.lastUsedAt,
      )
      .run();
    return { created: result.meta.changes > 0 };
  }

  async listPasskeys(userId: string): Promise<Passkey[]> {
    const { results } = await this.#db
      .prepare(
        `SELECT ${PASSKEY_COLUMNS} FROM passkeys WHERE user_id = ? ORDER BY created_at, credential_id`,
      )
      .bind(userId)
      .all<PasskeyRow>();
    return results.map(toPasskey);
  }

  async findPasskey(credentialId: string): Promise<Passkey | null> {
    const row = await this.#db
      .prepare(`SELECT ${PASSKEY_COLUMNS} FROM passkeys WHERE credential_id = ?`)
      .bind(credentialId)
      .first<PasskeyRow>();
    return row ? toPasskey(row) : null;
  }

  async touchPasskey(
    userId: string,
    credentialId: string,
    signCount: number,
    usedAt: number,
  ): Promise<void> {
    await this.#db
      .prepare(
        "UPDATE passkeys SET sign_count = ?, last_used_at = ? WHERE credential_id = ? AND user_id = ?",
      )
      .bind(signCount, usedAt, credentialId, userId)
      .run();
  }

  async createSession(userId: string, session: Session): Promise<void> {
    assertOwnedBy(userId, session);
    await this.#db
      .prepare(`INSERT INTO sessions (${SESSION_COLUMNS}) VALUES (?, ?, ?, ?)`)
      .bind(session.idHash, userId, session.expiresAt, session.createdAt)
      .run();
  }

  async findSession(idHash: string): Promise<Session | null> {
    const row = await this.#db
      .prepare(`SELECT ${SESSION_COLUMNS} FROM sessions WHERE id_hash = ?`)
      .bind(idHash)
      .first<SessionRow>();
    return row ? toSession(row) : null;
  }

  async extendSession(
    userId: string,
    idHash: string,
    expiresAt: number,
  ): Promise<void> {
    await this.#db
      .prepare("UPDATE sessions SET expires_at = ? WHERE id_hash = ? AND user_id = ?")
      .bind(expiresAt, idHash, userId)
      .run();
  }

  async deleteSession(userId: string, idHash: string): Promise<void> {
    await this.#db
      .prepare("DELETE FROM sessions WHERE id_hash = ? AND user_id = ?")
      .bind(idHash, userId)
      .run();
  }

  async deleteUser(userId: string): Promise<void> {
    // One batch: the user row goes last, after the rows that point at it.
    await this.#db.batch([
      this.#db.prepare("DELETE FROM passkeys WHERE user_id = ?").bind(userId),
      this.#db.prepare("DELETE FROM sessions WHERE user_id = ?").bind(userId),
      this.#db.prepare("DELETE FROM users WHERE id = ?").bind(userId),
    ]);
  }

  async purgeExpiredSessions(now: number): Promise<number> {
    const result = await this.#db
      .prepare("DELETE FROM sessions WHERE expires_at <= ?")
      .bind(now)
      .run();
    return result.meta.changes;
  }
}

function toUser(row: UserRow): User {
  return {
    id: row.id,
    googleSub: row.google_sub,
    email: row.email,
    createdAt: row.created_at,
    name: row.name,
    pictureUrl: row.picture_url,
  };
}

function toPasskey(row: PasskeyRow): Passkey {
  return {
    credentialId: row.credential_id,
    userId: row.user_id,
    publicKey: row.public_key,
    signCount: row.sign_count,
    transports: row.transports ? (JSON.parse(row.transports) as string[]) : [],
    createdAt: row.created_at,
    lastUsedAt: row.last_used_at,
  };
}

function toSession(row: SessionRow): Session {
  return {
    idHash: row.id_hash,
    userId: row.user_id,
    expiresAt: row.expires_at,
    createdAt: row.created_at,
  };
}
