// The Android app's nudge list (ADR 0025): the app rings exact alarms from a list it fetches here,
// so they ring with no signal once fetched.
//
//   GET /api/nudges/connect?key=&next=
//                         The Android app opens this, full screen in Chrome, until a fetch with its
//                         key works. Chrome sends the session cookie; when someone is signed in, the
//                         key may then read their nudges. Always redirects to `next` (a path on this
//                         site), so the person lands where the app was going.
//   GET /api/nudges?tz=   (`Authorization: Bearer <key>`) the whole day's list: `{ type:
//                         "ankr.nudges", version: 1, nudges, tomorrowMorning, alerts, logs }`
//                         (src/core/nudges.ts). `alerts` is Settings › My rhythm (ADR 0027): the
//                         stored values, so with `nudgesOn` false the app rings nothing and
//                         `nudges` is empty; so too while My rhythm's "Pause all alerts" is on
//                         (`paused` in the routines, ADR 0032). The timings are already applied.
//
// Anyone who gets the signed-in person to open a connect link with their own key could read that
// person's nudge list (meal-gap times only, nothing else) until the key ends or Delete account
// removes it. Accepted for a one-person app (ADR 0025): Chrome doesn't mark the Android app's
// launch in a way a page can't copy (Didi's phone sent no `Sec-Fetch-Site: none`, 2026-12-17).
//
// A key is stored like a session (ADR 0012): D1 keeps only SHA-256 of "nudge-key:" + key, so a key
// is never a session cookie and a session cookie is never a key. It lasts 30 days from its last
// use, refreshed at most once a day, and reads nothing but this list. Delete account removes it
// with the user's sessions.

import { alertsView, DEFAULT_ALERTS, nudgeTiming } from "../core/alerts.ts";
import { dayFor } from "../core/day-rules.ts";
import { nudgeMessage } from "../core/nudges.ts";
import type { AuthStore, Clock, EntryRepo } from "../core/ports.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../core/types.ts";
import type { Authenticator } from "./auth.ts";
import { sha256Hex } from "./crypto.ts";
import { ApiError, invalid, json } from "./http.ts";
import { SESSION_REFRESH_AFTER_MS, SESSION_TTL_MS } from "./session.ts";
import { parseTimeZone } from "./validate.ts";

export const NUDGES_PATH = "/api/nudges";
export const NUDGE_CONNECT_PATH = "/api/nudges/connect";

/** 32 random bytes in base64url, as the Android app makes them. */
const KEY_PATTERN = /^[A-Za-z0-9_-]{43}$/;

export interface NudgeRouteDeps {
  repo: EntryRepo;
  store: AuthStore;
  clock: Clock;
  /** The session cookie, for the connect step. */
  auth: Authenticator;
}

/** The stored hash of an app key: never the same as a session cookie's. */
export const nudgeKeyHash = (key: string) => sha256Hex(`nudge-key:${key}`);

/** Builds the handler for `/api/nudges` and `/api/nudges/connect`. */
export function createNudgeRoutes(
  deps: NudgeRouteDeps,
): (request: Request) => Promise<Response> {
  return async (request) => {
    try {
      const { pathname } = new URL(request.url);
      if (pathname === NUDGE_CONNECT_PATH) {
        if (request.method !== "GET") throw notAllowed("GET");
        return await connect(request, deps);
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

/**
 * Lets the app's key read the signed-in person's nudges, then redirects to `next`. Nothing is
 * registered without a session, for a malformed key, or for a key that already reads someone
 * else's nudges; the redirect happens anyway.
 */
async function connect(
  request: Request,
  { store, clock, auth }: NudgeRouteDeps,
): Promise<Response> {
  const url = new URL(request.url);
  const key = url.searchParams.get("key") ?? "";
  const next = safeNext(url.searchParams.get("next"));
  if (KEY_PATTERN.test(key)) {
    const userId = await auth.userIdFor(request);
    if (userId) await register(store, userId, key, clock.now());
  }
  return new Response(null, {
    status: 302,
    headers: {
      location: next,
      "cache-control": "no-store",
      "referrer-policy": "no-referrer",
    },
  });
}

/** A path on this site to land on: `/` for anything else (another site, `//host`, a backslash). */
export function safeNext(next: string | null): string {
  if (
    next === null ||
    !next.startsWith("/") ||
    next.startsWith("//") ||
    next.includes("\\")
  ) {
    return "/";
  }
  return next;
}

/** Stores (or refreshes) the key for `userId`; a key already someone else's is left alone. */
async function register(
  store: AuthStore,
  userId: string,
  key: string,
  now: number,
): Promise<void> {
  const idHash = await nudgeKeyHash(key);
  const found = await store.findSession(idHash);
  if (found && found.userId !== userId) return;
  if (found) {
    await store.extendSession(userId, idHash, now + SESSION_TTL_MS);
    return;
  }
  await store.createSession(userId, {
    idHash,
    userId,
    expiresAt: now + SESSION_TTL_MS,
    createdAt: now,
  });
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
  const [entries, closed, stored, routines] = await Promise.all([
    repo.listDay(userId, day),
    repo.getClosedDay(userId, day),
    repo.getAlerts(userId),
    repo.getRoutines(userId),
  ]);
  // "Pause all alerts" in My rhythm (ADR 0032): no food nudge rings either.
  const paused = routines?.paused ?? false;
  const alerts = stored ?? DEFAULT_ALERTS;
  const message = nudgeMessage(
    {
      day,
      entries,
      closed,
      tz,
      cutoffMinutes,
      now,
      timing: nudgeTiming(alerts),
      routines,
    },
    true,
  );
  return json(
    {
      ...message,
      nudges: alerts.nudgesOn && !paused ? message.nudges : [],
      alerts: alertsView(alerts),
      // Today's log times, earliest first: the knots on the large banner's rope (spec section 3).
      logs: entries.map((e) => e.startedAt).sort((a, b) => a - b),
    },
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
