// The account routes (ADR 0020), for Settings › Your data:
//
//   GET    /api/account          who is signed in, for the Account sheet: `{ email, name,
//                                pictureUrl }` (name and photo from Google, ADR 0027; null
//                                until the next Google sign-in)
//   GET    /api/account/export   the user's whole log as a zip download (./export.ts)
//   DELETE /api/account          Delete account: body `{"confirm": true}`; answers 200 and clears
//                                the session cookie
//
// Delete removes, in order: every R2 file under the user's prefix, their entries, photo rows,
// closed days and settings, then their passkeys, sessions and user row. Sign-in data goes last, so
// a failure part way leaves the user able to sign in and try again. Like ./api.ts, a request is
// matched (404), its method checked (405), its user found (401), then acted on; nothing here logs
// ids, keys or what was deleted.

import {
  userPrefix,
  type AuthStore,
  type Clock,
  type EntryRepo,
  type PhotoStore,
} from "../core/ports.ts";
import type { Authenticator } from "./auth.ts";
import { clearCookie } from "./cookies.ts";
import { exportFileName, exportZip } from "./export.ts";
import { ApiError, json } from "./http.ts";
import { SESSION_COOKIE } from "./session.ts";
import { readJsonObject } from "./validate.ts";

export interface AccountDeps {
  repo: EntryRepo;
  photos: PhotoStore;
  store: AuthStore;
  clock: Clock;
  auth: Authenticator;
}

/** Builds the handler for `/api/account` and `/api/account/export`. */
export function createAccountRoutes(
  deps: AccountDeps,
): (request: Request) => Promise<Response> {
  return async (request) => {
    try {
      return await route(request, deps);
    } catch (error) {
      if (error instanceof ApiError) return error.toResponse();
      console.error(
        "account: unexpected error",
        error instanceof Error ? error.name : "unknown",
      );
      return json({ error: "internal" }, 500);
    }
  };
}

async function route(request: Request, deps: AccountDeps): Promise<Response> {
  const { pathname } = new URL(request.url);
  const method = request.method;
  if (pathname === "/api/account/export") {
    if (method !== "GET") throw methodNotAllowed("GET");
    return exportAccount(await userOf(request, deps), deps);
  }
  if (pathname === "/api/account") {
    if (method === "GET") return getAccount(await userOf(request, deps), deps);
    if (method !== "DELETE") throw methodNotAllowed("GET, DELETE");
    return deleteAccount(await userOf(request, deps), request, deps);
  }
  throw new ApiError(404, "not_found");
}

function methodNotAllowed(allow: string): ApiError {
  return new ApiError(405, "method_not_allowed", { headers: { allow } });
}

async function userOf(request: Request, deps: AccountDeps): Promise<string> {
  const userId = await deps.auth.userIdFor(request);
  if (!userId) throw new ApiError(401, "unauthorized");
  return userId;
}

async function getAccount(userId: string, deps: AccountDeps): Promise<Response> {
  const user = await deps.store.getUser(userId);
  if (!user) throw new ApiError(401, "unauthorized");
  return json(
    { email: user.email, name: user.name, pictureUrl: user.pictureUrl },
    200,
    { "cache-control": "no-store" },
  );
}

async function exportAccount(userId: string, deps: AccountDeps): Promise<Response> {
  const now = deps.clock.now();
  const zip = await exportZip(deps, userId, now);
  if (!zip) throw new ApiError(401, "unauthorized");
  return new Response(zip, {
    status: 200,
    headers: {
      "content-type": "application/zip",
      "content-disposition": `attachment; filename="${exportFileName(now)}"`,
      "cache-control": "no-store",
    },
  });
}

async function deleteAccount(
  userId: string,
  request: Request,
  deps: AccountDeps,
): Promise<Response> {
  const body = await readJsonObject(request);
  if (body.confirm !== true)
    throw new ApiError(400, "invalid_request", { field: "confirm" });
  await deps.photos.deleteUnder(userPrefix(userId));
  await deps.repo.deleteAll(userId);
  await deps.store.deleteUser(userId);
  return json({ deleted: true }, 200, { "set-cookie": clearCookie(SESSION_COOKIE) });
}
