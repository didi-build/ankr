// Google sign-in, the OAuth 2.0 code flow with PKCE (ADR 0012, rule 1; ADR 0018).
//
// The Worker sends the phone to Google with a random `state`, a PKCE challenge and a `nonce`, then
// trades the one-time code for an ID token at Google's token endpoint, server to server over TLS,
// with the client secret. OpenID Connect Core 3.1.3.7 lets a client that gets the ID token straight
// from the token endpoint this way skip the token's signature check; the claims below are still
// checked. The Worker reads only `sub`, `email`, `name` and `picture` from it (the last two for the
// Account sheet, ADR 0027) and drops every Google token. Google may leave `name` or `picture` out of
// the ID token (it does for some Google Workspace accounts), so when one is missing the Worker asks
// Google's userinfo endpoint once with the access token from the same exchange, then drops it.
//
// Docs: https://developers.google.com/identity/openid-connect/openid-connect

import { fromBase64Url } from "./crypto.ts";

export const GOOGLE_AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth";
export const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
export const GOOGLE_USERINFO_URL = "https://openidconnect.googleapis.com/v1/userinfo";
const GOOGLE_ISSUERS = new Set(["https://accounts.google.com", "accounts.google.com"]);

/** The Google account an ID token proves. */
export interface GoogleIdentity {
  sub: string;
  email: string;
  /** The account's display name, or null if Google sent none. */
  name: string | null;
  /** The account's photo (an https address on Google's servers), or null. */
  picture: string | null;
}

/** Why a Google sign-in was refused. Carries no data from Google. */
export class GoogleSignInError extends Error {
  constructor(reason: string) {
    super(reason);
    this.name = "GoogleSignInError";
  }
}

/** The URL that starts Google's consent screen. */
export function googleAuthUrl(options: {
  clientId: string;
  redirectUri: string;
  state: string;
  nonce: string;
  codeChallenge: string;
}): string {
  const url = new URL(GOOGLE_AUTH_URL);
  url.search = new URLSearchParams({
    client_id: options.clientId,
    redirect_uri: options.redirectUri,
    response_type: "code",
    scope: "openid email profile",
    state: options.state,
    nonce: options.nonce,
    code_challenge: options.codeChallenge,
    code_challenge_method: "S256",
    prompt: "select_account",
  }).toString();
  return url.toString();
}

/** What Google's token endpoint answers: the ID token, and the access token if it sent one. */
export interface GoogleTokens {
  idToken: string;
  /** Used at most once, for the userinfo call below, and never stored. */
  accessToken: string | null;
}

/** Trades the callback's one-time code for Google's tokens (none of them is kept). */
export async function exchangeCode(
  fetcher: typeof fetch,
  options: {
    clientId: string;
    clientSecret: string;
    code: string;
    codeVerifier: string;
    redirectUri: string;
  },
): Promise<GoogleTokens> {
  const answer = await fetcher(GOOGLE_TOKEN_URL, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: options.clientId,
      client_secret: options.clientSecret,
      code: options.code,
      code_verifier: options.codeVerifier,
      redirect_uri: options.redirectUri,
      grant_type: "authorization_code",
    }).toString(),
  });
  if (!answer.ok) throw new GoogleSignInError("token_exchange_failed");
  const body: unknown = await answer.json();
  const tokens = body as { id_token?: unknown; access_token?: unknown } | null;
  const idToken = tokens?.id_token;
  if (typeof idToken !== "string") throw new GoogleSignInError("no_id_token");
  const accessToken = tokens?.access_token;
  return {
    idToken,
    accessToken:
      typeof accessToken === "string" && accessToken !== "" ? accessToken : null,
  };
}

/**
 * Fills a missing name or photo from Google's userinfo endpoint. Only fills gaps: the ID token's
 * values win, the answer must be for the same `sub`, and any failure keeps the identity as it was
 * (a missing photo never blocks sign-in).
 */
export async function withProfile(
  fetcher: typeof fetch,
  identity: GoogleIdentity,
  accessToken: string | null,
): Promise<GoogleIdentity> {
  if (!accessToken || (identity.name !== null && identity.picture !== null))
    return identity;
  try {
    const answer = await fetcher(GOOGLE_USERINFO_URL, {
      headers: { authorization: `Bearer ${accessToken}` },
    });
    if (!answer.ok) return identity;
    const body: unknown = await answer.json();
    if (typeof body !== "object" || body === null) return identity;
    const profile = body as Record<string, unknown>;
    if (profile.sub !== identity.sub) return identity;
    return {
      ...identity,
      name: identity.name ?? shortText(profile.name),
      picture: identity.picture ?? httpsUrl(profile.picture),
    };
  } catch {
    return identity;
  }
}

/**
 * The identity in an ID token from Google's token endpoint, after checking its issuer, audience,
 * expiry, nonce and that Google verified the email.
 */
export function readIdToken(
  idToken: string,
  expected: { clientId: string; nonce: string; now: number },
): GoogleIdentity {
  const claims = decodeClaims(idToken);
  const audience = claims.aud;
  const audiences = Array.isArray(audience) ? audience : [audience];
  if (typeof claims.iss !== "string" || !GOOGLE_ISSUERS.has(claims.iss)) {
    throw new GoogleSignInError("wrong_issuer");
  }
  if (!audiences.includes(expected.clientId))
    throw new GoogleSignInError("wrong_audience");
  if (typeof claims.exp !== "number" || claims.exp * 1000 <= expected.now) {
    throw new GoogleSignInError("expired");
  }
  if (claims.nonce !== expected.nonce) throw new GoogleSignInError("wrong_nonce");
  if (claims.email_verified !== true) throw new GoogleSignInError("email_not_verified");
  if (typeof claims.sub !== "string" || claims.sub === "") {
    throw new GoogleSignInError("no_subject");
  }
  if (typeof claims.email !== "string" || claims.email === "") {
    throw new GoogleSignInError("no_email");
  }
  return {
    sub: claims.sub,
    email: claims.email,
    name: shortText(claims.name),
    picture: httpsUrl(claims.picture),
  };
}

/** A display name, trimmed and at most 200 characters; null for anything else. */
function shortText(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return trimmed === "" ? null : trimmed.slice(0, 200);
}

/** An https address of at most 2,000 characters; null for anything else. */
function httpsUrl(value: unknown): string | null {
  if (typeof value !== "string" || value.length > 2000) return null;
  try {
    return new URL(value).protocol === "https:" ? value : null;
  } catch {
    return null;
  }
}

function decodeClaims(idToken: string): Record<string, unknown> {
  const parts = idToken.split(".");
  if (parts.length !== 3) throw new GoogleSignInError("malformed_token");
  try {
    const bytes = fromBase64Url(parts[1]!);
    if (!bytes) throw new Error("not base64url");
    const claims: unknown = JSON.parse(new TextDecoder().decode(bytes));
    if (typeof claims !== "object" || claims === null) throw new Error("not an object");
    return claims as Record<string, unknown>;
  } catch {
    throw new GoogleSignInError("malformed_token");
  }
}

/** Whether a Google email is the allowed one (ADR 0013): trimmed, case ignored. */
export function isAllowedEmail(email: string, allowedEmail: string): boolean {
  const wanted = allowedEmail.trim().toLowerCase();
  return wanted !== "" && email.trim().toLowerCase() === wanted;
}
