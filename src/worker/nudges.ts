// The Android app's nudge list (ADR 0025): the app rings exact alarms from a list it fetches here,
// so they ring with no signal once fetched.
//
//   POST /api/nudges/keys   (session cookie) body `{ key }`: lets this app key read the caller's
//                           nudges. The Android app makes the key and hands it to the page it opens
//                           (src/app/nudge-key.ts); the page, signed in, registers it here.
//   GET  /api/nudges?tz=    (`Authorization: Bearer <key>`) the whole day's list: `{ type: "ankr.nudges",
//                           version: 1, nudges, tomorrowMorning }` (src/core/nudges.ts).
//
// A key is stored like a session (ADR 0012): D1 keeps only SHA-256 of "nudge-key:" + key, so a key
// is never a session cookie and a session cookie is never a key. It lasts 30 days from its last
// use, refreshed at most once a day, and reads nothing but this list. Delete account removes it
// with the user's sessions.

import { dayFor } from "../core/day-rules.ts";
import { nudgeMessage } from "../core/nudges.ts";
import type { AuthStore, Clock, EntryRepo } from "../core/ports.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../core/types.ts";
import type { Authenticator } from "./auth.ts";
import { sha256Hex } from "./crypto.ts";
import { ApiError, invalid, json } from "./http.ts";
import { SESSION_REFRESH_AFTER_MS, SESSION_TTL_MS } from "./session.ts";
import { parseTimeZone, readJsonObject } from "./validate.ts";

export const NUDGES_PATH = "/api/nudges";
export const NUDGE_KEYS_PATH = "/api/nudges/keys";

/** 32 random bytes in base64url, as the Android app makes them. */
const KEY_PATTERN = /^[A-Za-z0-9_-]{43}$/;

export interface NudgeRouteDeps {
  repo: EntryRepo;
  store: AuthStore;
  clock: Clock;
  /** The session cookie, for registering a key. */
  auth: Authenticator;
}

/** The stored hash of an app key: never the same as a session cookie's. */
export const nudgeKeyHash = (key: string) => sha256Hex(`nudge-key:${key}`);

/** Builds the handler for `/api/nudges` and `/api/nudges/keys`. */
export function createNudgeRoutes(
  deps: NudgeRouteDeps,
): (request: Request) => Promise<Response> {
  return async (request) => {
    try {
      const { pathname } = new URL(request.url);
      if (pathname === NUDGE_KEYS_PATH) {
        if (request.method !== "POST") throw notAllowed("POST");
        return await registerKey(request, deps);
      }
      if (pathname === NUDGES_PATH) {
        if (request.method !== "GET") throw notAllowed("GET");
        return await nudgeList(request, deps);
      }
      throw new ApiError(404, "not_found");
    } catch (error) {
      if (error instanceof ApiError) return error.toResponse();
      console.error(
        "nudges: unexpected error",
        error instanceof Error ? error.name : "unknown",
      );
      return json({ error: "internal" }, 500);
    }
  };
}

const notAllowed = (allow: string) =>
  new ApiError(405, "method_not_allowed", { headers: { allow } });

/** 204 once the key reads the caller's nudges; 409 when it already reads someone else's. */
async function registerKey(
  request: Request,
  { store, clock, auth }: NudgeRouteDeps,
): Promise<Response> {
  const userId = await auth.userIdFor(request);
  if (!userId) throw new ApiError(401, "unauthorized");
  const { key } = await readJsonObject(request);
  if (typeof key !== "string" || !KEY_PATTERN.test(key)) throw invalid("key");
  const idHash = await nudgeKeyHash(key);
  const now = clock.now();
  const found = await store.findSession(idHash);
  if (found && found.userId !== userId)
    throw new ApiError(409, "key_taken", { field: "key" });
  if (found) {
    await store.extendSession(userId, idHash, now + SESSION_TTL_MS);
  } else {
    await store.createSession(userId, {
      idHash,
      userId,
      expiresAt: now + SESSION_TTL_MS,
      createdAt: now,
    });
  }
  return new Response(null, { status: 204 });
}

/**
 * Today's nudges for the key's owner, in their time zone: the whole day, past ones included, so the
 * list only changes when the plan does. Fetching it every 15 minutes then never clears a nudge
 * that is showing; the app rings only those still to come.
 */
async function nudgeList(
  request: Request,
  { repo, store, clock }: NudgeRouteDeps,
): Promise<Response> {
  const userId = await keyOwner(request, store, clock.now());
  if (!userId) throw new ApiError(401, "unauthorized");
  const url = new URL(request.url);
  const settings = await repo.getSettings(userId);
  const asked = url.searchParams.get("tz");
  // The time zone saved in Settings wins; the phone's own is for an account that saved none.
  const tz = settings?.tz ?? (asked === null ? null : parseTimeZone(asked));
  if (!tz) throw invalid("tz");
  const cutoffMinutes = settings?.dayCutoffMinutes ?? DEFAULT_DAY_CUTOFF_MINUTES;
  const now = clock.now();
  const day = dayFor(now, tz, cutoffMinutes);
  const [entries, closed] = await Promise.all([
    repo.listDay(userId, day),
    repo.getClosedDay(userId, day),
  ]);
  return json(
    nudgeMessage({ day, entries, closed, tz, cutoffMinutes, now }, true),
    200,
    {
      "cache-control": "no-store",
    },
  );
}

/** The user an app key reads for, refreshing it when due; null for no key or an ended one. */
async function keyOwner(
  request: Request,
  store: AuthStore,
  now: number,
): Promise<string | null> {
  const match = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(
    request.headers.get("authorization") ?? "",
  );
  if (!match) return null;
  const idHash = await nudgeKeyHash(match[1]!);
  const found = await store.findSession(idHash);
  if (!found || found.expiresAt <= now) return null;
  if (now - (found.expiresAt - SESSION_TTL_MS) >= SESSION_REFRESH_AFTER_MS) {
    await store.extendSession(found.userId, idHash, now + SESSION_TTL_MS);
  }
  return found.userId;
}
