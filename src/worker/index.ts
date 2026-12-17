// The project's Worker: its backend at `/api`, beside the site's static assets (Foreman's ADR 0118
// appendix E item 2, D-438, D-439). Cloudflare runs it only for the paths `assets.run_worker_first`
// lists in wrangler.jsonc (`/api/*`), and for a request outside `/api` that matches no file and is
// not a browser navigation: from the compatibility date 2025-04-01 a navigation that matches no
// file gets the site's `index.html` without running the Worker. Every other request is a free
// asset request.
//
// - `GET /api/health` (or HEAD) answers 200 with exactly `{"status":"ok"}`. Foreman's staging check
//   reads it after each deploy of a build with a Worker, and Foreman's placeholder Worker answers
//   the same before the first build (its O-159 and O-160). Another method answers a JSON 405.
// - Every other path answers a JSON 404, `{"error":"not_found"}`, inside `/api` and outside it.
//   Outside `/api` there is no site to fall back to: Foreman binds only `DB` and `BUCKET` on staging, no
//   `ASSETS`, and such a request is not a page load (a script's fetch of a missing file, say).
//
// - `GET /api/privacy/contact` answers the privacy contact address, signed in or not (./privacy.ts).
// - Paths under `/api/auth/` are sign-in (./auth-routes.ts, ADR 0012 and ADR 0018): Google once,
//   then passkeys, on hashed session cookies (./session.ts).
// - `/api/account` and `/api/account/export` are Delete account and Export (./account.ts,
//   ADR 0020).
// - `/api/nudges` and `/api/nudges/keys` are the Android app's nudge list (./nudges.ts,
//   ADR 0025): read with the app's own key, registered by the signed-in page.
// - Every other path under `/api/` goes to the data routes in ./api.ts (entries, photos, days,
//   settings), wired here to D1 (`DB`), R2 (`BUCKET`) and the session cookie: no session, no data
//   (401).
// - When a request's session was refreshed, its answer re-sends the cookie with a fresh 30 days.
//
// Keep `/api/health` as it is. Bindings and secrets: see `Env` below and docs/runbooks/deploy.md.
// This module exports only the handler: the Workers runtime reads every other export as an
// entrypoint and refuses a constant, which CI's local run of the bundle catches.

import { D1AuthStore } from "../adapters/d1/auth-store.ts";
import { D1EntryRepo } from "../adapters/d1/entry-repo.ts";
import type { D1Database } from "../adapters/d1/d1.ts";
import { R2PhotoStore } from "../adapters/r2/photo-store.ts";
import type { R2Bucket } from "../adapters/r2/r2.ts";
import type { Clock, IdSource } from "../core/ports.ts";
import { createAccountRoutes } from "./account.ts";
import { createApi } from "./api.ts";
import { createAuthRoutes, type AuthSecrets } from "./auth-routes.ts";
import { withCookies } from "./cookies.ts";
import { ApiError, json } from "./http.ts";
import { createNudgeRoutes, NUDGES_PATH } from "./nudges.ts";
import { PRIVACY_CONTACT_PATH, privacyContact } from "./privacy.ts";
import { SESSION_COOKIE, SessionAuthenticator } from "./session.ts";

/**
 * What the Worker is given. Foreman sets the bindings on staging and takes none from the build.
 * Secrets the Worker needs are added here by name and listed in ./required-secrets.json; their
 * values are set through Foreman's "Set project secret" form, never in the repository.
 */
export interface Env extends AuthSecrets {
  /**
   * The project's D1 database: `<slug>-staging` on staging, a local SQLite file under
   * `.wrangler/` in `wrangler dev`. Its tables come from `migrations/*.sql`.
   */
  DB: D1Database;
  /**
   * The project's private R2 bucket for photo files (ADR 0009): `<slug>-staging` on staging, a
   * local bucket under `.wrangler/` in `wrangler dev`. Read and written only through ./api.ts.
   */
  BUCKET: R2Bucket;
  // Secrets, from `AuthSecrets` (./auth-routes.ts), listed in ./required-secrets.json:
  // GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, SESSION_SECRET, ALLOWED_EMAIL. Locally they come from
  // `.dev.vars` (git-ignored). Sign-in answers 503 until all four are set.
  /** Where to write with privacy questions (./privacy.ts); shown on the landing page. */
  PRIVACY_CONTACT?: string;
}

/** The health answer Foreman's staging check requires. */
const HEALTH_PATH = "/api/health";

const systemClock: Clock = { now: () => Date.now() };
const randomIds: IdSource = { newId: () => crypto.randomUUID() };

/** Answers one request. */
async function handleRequest(request: Request, env: Env): Promise<Response> {
  const { pathname } = new URL(request.url);
  if (pathname === HEALTH_PATH) {
    if (request.method !== "GET" && request.method !== "HEAD") {
      return json({ error: "method_not_allowed" }, 405, { allow: "GET, HEAD" });
    }
    return json({ status: "ok" }, 200);
  }
  if (pathname === PRIVACY_CONTACT_PATH) {
    try {
      return privacyContact(request, env.PRIVACY_CONTACT);
    } catch (error) {
      if (error instanceof ApiError) return error.toResponse();
      throw error;
    }
  }
  if (pathname.startsWith("/api/")) {
    const store = new D1AuthStore(env.DB);
    const session = new SessionAuthenticator(store, systemClock);
    const repo = new D1EntryRepo(env.DB);
    const photos = new R2PhotoStore(env.BUCKET);
    const handler = pathname.startsWith("/api/auth/")
      ? createAuthRoutes({
          store,
          clock: systemClock,
          ids: randomIds,
          secrets: env,
          session,
          fetch: (input, init) => fetch(input, init),
        })
      : pathname === "/api/account" || pathname.startsWith("/api/account/")
        ? createAccountRoutes({
            repo,
            photos,
            store,
            clock: systemClock,
            auth: session,
          })
        : pathname === NUDGES_PATH || pathname.startsWith(`${NUDGES_PATH}/`)
          ? createNudgeRoutes({ repo, store, clock: systemClock, auth: session })
          : createApi({ repo, photos, clock: systemClock, auth: session });
    const answer = await handler(request);
    // An answer that sets the session cookie itself (Delete account clears it) keeps its own.
    const setsSession =
      answer.headers.get("set-cookie")?.includes(SESSION_COOKIE) ?? false;
    return session.refreshCookie && !setsSession
      ? withCookies(answer, [session.refreshCookie])
      : answer;
  }
  return json({ error: "not_found" }, 404);
}

/** The module's one export: the handler the Workers runtime calls with the bindings in `env`. */
const worker: { fetch(request: Request, env: Env): Promise<Response> } = {
  fetch: handleRequest,
};

export default worker;
