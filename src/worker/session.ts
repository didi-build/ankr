// Sessions (ADR 0012, rules 3 and 5). A session token is 32 random bytes; D1 holds only their
// SHA-256, so a leaked `sessions` table can't sign anyone in. A session lasts 30 days from its last
// refresh and is refreshed on use, at most once a day so a busy day writes D1 once.
//
// The web app carries the token in an HttpOnly cookie. The Flutter app (ADR 0029) carries the same
// kind of token in an `Authorization: Bearer` header and keeps it in the phone's secure storage; a
// header session is refreshed the same way, without a cookie. A request with a header is read by
// its header alone, so a stray cookie can't stand in for it.

import type { AuthStore, Clock } from "../core/ports.ts";
import type { Authenticator } from "./auth.ts";
import { clearCookie, readCookie, setCookie } from "./cookies.ts";
import { randomToken, sha256Hex } from "./crypto.ts";

export const SESSION_COOKIE = "__Host-ankr_session";
const DAY_MS = 24 * 60 * 60 * 1000;
/** How long a session lasts without use. */
export const SESSION_TTL_MS = 30 * DAY_MS;
/** A session is refreshed once it has run this long since its last refresh. */
export const SESSION_REFRESH_AFTER_MS = DAY_MS;

/** Starts a session for `userId` and answers the `Set-Cookie` value that carries it. */
export async function startSession(
  store: AuthStore,
  userId: string,
  now: number,
): Promise<string> {
  return sessionCookie(await startSessionToken(store, userId, now));
}

/** Starts a session for `userId` and answers its token, for the app to send as a bearer token. */
export async function startSessionToken(
  store: AuthStore,
  userId: string,
  now: number,
): Promise<string> {
  const token = randomToken();
  // The retention purge (ADR 0020): ended sessions, everyone's, go whenever someone signs in.
  await store.purgeExpiredSessions(now);
  await store.createSession(userId, {
    idHash: await sha256Hex(token),
    userId,
    expiresAt: now + SESSION_TTL_MS,
    createdAt: now,
  });
  return token;
}

/** A session token is 32 random bytes in base64url: 43 characters of A-Z, a-z, 0-9, - and _. */
const TOKEN_SHAPE = /^[A-Za-z0-9_-]{43}$/;

/**
 * The request's session token and where it came from: the `Authorization: Bearer` header when the
 * request has one (the app), otherwise the session cookie (the web app). Null when there is none,
 * or when the header is not a well-formed bearer token.
 */
export function readSessionToken(
  request: Request,
): { token: string; via: "header" | "cookie" } | null {
  const header = request.headers.get("authorization");
  if (header !== null) {
    const match = /^Bearer ([^\s]+)$/.exec(header.trim());
    return match && TOKEN_SHAPE.test(match[1]!)
      ? { token: match[1]!, via: "header" }
      : null;
  }
  const token = readCookie(request, SESSION_COOKIE);
  return token ? { token, via: "cookie" } : null;
}

function sessionCookie(token: string): string {
  return setCookie(SESSION_COOKIE, token, SESSION_TTL_MS / 1000);
}

/**
 * The session-cookie `Authenticator`. It looks the session up the first time it is asked (so a
 * route that never needs a user never touches D1), refreshes it when due, and leaves the cookie to
 * re-send in `refreshCookie`, which the caller adds to its answer.
 */
export class SessionAuthenticator implements Authenticator {
  readonly #store: AuthStore;
  readonly #clock: Clock;
  #found: Promise<{ userId: string; idHash: string } | null> | undefined;
  /** A `Set-Cookie` value to send back when the session was refreshed; otherwise null. */
  refreshCookie: string | null = null;

  constructor(store: AuthStore, clock: Clock) {
    this.#store = store;
    this.#clock = clock;
  }

  async userIdFor(request: Request): Promise<string | null> {
    this.#found ??= this.#find(request);
    return (await this.#found)?.userId ?? null;
  }

  /** Ends the request's session, if any, and answers the `Set-Cookie` value that clears it. */
  async signOut(request: Request): Promise<string> {
    this.#found ??= this.#find(request);
    const found = await this.#found;
    if (found) await this.#store.deleteSession(found.userId, found.idHash);
    this.refreshCookie = null;
    return clearCookie(SESSION_COOKIE);
  }

  async #find(request: Request): Promise<{ userId: string; idHash: string } | null> {
    const found = readSessionToken(request);
    if (!found) return null;
    const { token, via } = found;
    const idHash = await sha256Hex(token);
    const session = await this.#store.findSession(idHash);
    const now = this.#clock.now();
    if (!session || session.expiresAt <= now) return null;
    const refreshedAt = session.expiresAt - SESSION_TTL_MS;
    if (now - refreshedAt >= SESSION_REFRESH_AFTER_MS) {
      await this.#store.extendSession(session.userId, idHash, now + SESSION_TTL_MS);
      if (via === "cookie") this.refreshCookie = sessionCookie(token);
    }
    return { userId: session.userId, idHash };
  }
}
