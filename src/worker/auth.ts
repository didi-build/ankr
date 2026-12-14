// Who is calling. Every `/api` route except health needs a user (docs/architecture/overview.md,
// "Inbound: the API"); handlers ask an `Authenticator` and answer 401 when it finds no one.
//
// Until sign-in lands (ticket 6, ADR 0012) the only authenticator is the dev guard below: a fixed
// user for local runs, and nobody anywhere else, so staging answers 401 to every data route.
// Ticket 6 replaces `devGuard` with the session-cookie authenticator and deletes it.

/** Finds the signed-in user for a request, or null when there is none. */
export interface Authenticator {
  userIdFor(request: Request): Promise<string | null>;
}

/** Nobody is signed in. What staging uses until sign-in lands. */
export const nobody: Authenticator = { userIdFor: async () => null };

/** The dev guard's fixed user. Not a real person: no name, a placeholder email. */
export const DEV_USER_ID = "00000000-0000-4000-8000-000000000001";

/** Set `ANKR_DEV_AUTH=on` in `.dev.vars` (git-ignored) to sign in as the dev user locally. */
export const DEV_AUTH_VAR = "ANKR_DEV_AUTH";

/** The hosts `wrangler dev` serves on. The dev guard never answers for any other host. */
const LOCAL_HOSTS = new Set(["localhost", "127.0.0.1", "[::1]"]);

/**
 * Whether the dev guard may run: only when `.dev.vars` turns it on AND the request came to a local
 * host. Both are needed, so a stray variable on staging (which is never served on localhost) still
 * signs nobody in.
 */
export function devGuardEnabled(flag: string | undefined, request: Request): boolean {
  return flag === "on" && LOCAL_HOSTS.has(new URL(request.url).hostname);
}

/**
 * The temporary dev-only guard: every request is the dev user. `prepare` runs before the first
 * answer (on D1 it makes the dev user's `users` row, which entries reference).
 */
export function devGuard(prepare: () => Promise<void> = async () => {}): Authenticator {
  let ready: Promise<void> | undefined;
  return {
    async userIdFor() {
      ready ??= prepare();
      await ready;
      return DEV_USER_ID;
    },
  };
}
