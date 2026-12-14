// Who is calling. Every `/api` route except health and sign-in needs a user
// (docs/architecture/overview.md, "Inbound: the API"); handlers ask an `Authenticator` and answer
// 401 when it finds no one. The Worker's authenticator is the session cookie (./session.ts,
// ADR 0012); tests pass their own.

/** Finds the signed-in user for a request, or null when there is none. */
export interface Authenticator {
  userIdFor(request: Request): Promise<string | null>;
}

/** Nobody is signed in. */
export const nobody: Authenticator = { userIdFor: async () => null };
