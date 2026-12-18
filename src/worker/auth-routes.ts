// The sign-in routes under `/api/auth` (ADR 0012; library and flow state in ADR 0018):
//
//   GET  /api/auth/google/start              302 to Google, with state, PKCE and nonce in a flow cookie
//   GET  /api/auth/google/callback           checks Google's answer and ALLOWED_EMAIL, starts a session,
//                                            302 to the sign-in page
//   POST /api/auth/passkey/register/options  (signed in) WebAuthn options to add a passkey
//   POST /api/auth/passkey/register/verify   (signed in) stores the new passkey's public key
//   POST /api/auth/passkey/login/options     WebAuthn options to sign in with any Ankr passkey
//   POST /api/auth/passkey/login/verify      checks the signature and starts a session
//   GET  /api/auth/session                   `{ signedIn, hasPasskey }`, never 401
//   POST /api/auth/sign-out                  ends the session
//
// The Google routes are page navigations, so they answer with redirects to the sign-in page
// (`/signin/`, with `?error=<code>` when sign-in was refused); the rest answer JSON. Passkeys are
// bound to the relying party `ankr.didi.build` (ADR 0008); `localhost` is accepted too, for
// `wrangler dev`. Nothing here logs request data, and no Google token is kept.

import {
  generateAuthenticationOptions,
  generateRegistrationOptions,
  verifyAuthenticationResponse,
  verifyRegistrationResponse,
  type AuthenticationResponseJSON,
  type RegistrationResponseJSON,
} from "@simplewebauthn/server";

import type { AuthStore, Clock, IdSource } from "../core/ports.ts";
import { clearCookie, withCookies } from "./cookies.ts";
import { fromBase64Url, randomToken, sha256Base64Url, toBase64Url } from "./crypto.ts";
import { openFlow, sealFlow } from "./flow-cookie.ts";
import {
  exchangeCode,
  withProfile,
  googleAuthUrl,
  GoogleSignInError,
  isAllowedEmail,
  readIdToken,
} from "./google.ts";
import { ApiError, json } from "./http.ts";
import { startSession, type SessionAuthenticator } from "./session.ts";
import { readJsonObject } from "./validate.ts";

/** The permanent address passkeys are bound to (ADR 0008). */
export const RP_ID = "ankr.didi.build";
const RP_NAME = "Ankr";
/** Hosts the sign-in routes answer for: the real one, and `wrangler dev`'s. */
const RP_HOSTS = new Set([RP_ID, "localhost"]);

/** Where the Google routes send the phone back to. */
export const SIGN_IN_PAGE = "/signin/";

export const GOOGLE_FLOW_COOKIE = "__Host-ankr_google";
export const PASSKEY_FLOW_COOKIE = "__Host-ankr_passkey";
const GOOGLE_FLOW_TTL_MS = 10 * 60 * 1000;
const PASSKEY_FLOW_TTL_MS = 5 * 60 * 1000;

/** The four secrets (src/worker/required-secrets.json). Sign-in answers 503 until all are set. */
export interface AuthSecrets {
  GOOGLE_CLIENT_ID?: string;
  GOOGLE_CLIENT_SECRET?: string;
  SESSION_SECRET?: string;
  ALLOWED_EMAIL?: string;
}

export interface AuthDeps {
  store: AuthStore;
  clock: Clock;
  ids: IdSource;
  secrets: AuthSecrets;
  /** The request's session; the same one the data routes use. */
  session: SessionAuthenticator;
  /** Used only for Google's token endpoint; tests pass a fake. */
  fetch: typeof fetch;
}

interface Config {
  clientId: string;
  clientSecret: string;
  sessionSecret: string;
  allowedEmail: string;
}

interface Call extends AuthDeps {
  request: Request;
  url: URL;
  config: Config;
  rpId: string;
}

type Handler = (call: Call) => Promise<Response>;

const ROUTES: Record<string, Partial<Record<string, Handler>>> = {
  "google/start": { GET: googleStart },
  "google/callback": { GET: googleCallback },
  "passkey/register/options": { POST: registerOptions },
  "passkey/register/verify": { POST: registerVerify },
  "passkey/login/options": { POST: loginOptions },
  "passkey/login/verify": { POST: loginVerify },
  session: { GET: sessionStatus },
  "sign-out": { POST: signOut },
};

/** Builds the `/api/auth/*` handler. */
export function createAuthRoutes(
  deps: AuthDeps,
): (request: Request) => Promise<Response> {
  return async (request) => {
    try {
      return await route(request, deps);
    } catch (error) {
      if (error instanceof ApiError) return error.toResponse();
      console.error(
        "auth: unexpected error",
        error instanceof Error ? error.name : "unknown",
      );
      return json({ error: "internal" }, 500);
    }
  };
}

async function route(request: Request, deps: AuthDeps): Promise<Response> {
  const url = new URL(request.url);
  const methods = ROUTES[url.pathname.replace(/^\/api\/auth\//, "")];
  if (!methods) throw new ApiError(404, "not_found");
  const handler = methods[request.method];
  if (!handler) {
    throw new ApiError(405, "method_not_allowed", {
      headers: { allow: Object.keys(methods).join(", ") },
    });
  }
  if (!RP_HOSTS.has(url.hostname)) throw new ApiError(404, "not_found");
  const config = readConfig(deps.secrets);
  if (!config) throw new ApiError(503, "sign_in_not_configured");
  return handler({ ...deps, request, url, config, rpId: url.hostname });
}

function readConfig(secrets: AuthSecrets): Config | null {
  const { GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, SESSION_SECRET, ALLOWED_EMAIL } =
    secrets;
  if (!GOOGLE_CLIENT_ID || !GOOGLE_CLIENT_SECRET || !SESSION_SECRET || !ALLOWED_EMAIL) {
    return null;
  }
  return {
    clientId: GOOGLE_CLIENT_ID,
    clientSecret: GOOGLE_CLIENT_SECRET,
    sessionSecret: SESSION_SECRET,
    allowedEmail: ALLOWED_EMAIL,
  };
}

// --- Google ----------------------------------------------------------------------------------

function callbackUrl(url: URL): string {
  return `${url.origin}/api/auth/google/callback`;
}

/** A redirect to the sign-in page, optionally with an error code, plus cookies. */
function toSignInPage(url: URL, cookies: string[], error?: string): Response {
  const target = new URL(SIGN_IN_PAGE, url.origin);
  if (error) target.searchParams.set("error", error);
  return withCookies(
    new Response(null, {
      status: 302,
      headers: { location: target.toString(), "cache-control": "no-store" },
    }),
    cookies,
  );
}

/** `GET /api/auth/google/start`: sends the phone to Google's consent screen. */
async function googleStart({ url, config, clock }: Call): Promise<Response> {
  const state = randomToken(16);
  const nonce = randomToken(16);
  const verifier = randomToken(32);
  const flow = await sealFlow(
    config.sessionSecret,
    GOOGLE_FLOW_COOKIE,
    { state, nonce, verifier },
    clock.now(),
    GOOGLE_FLOW_TTL_MS,
  );
  const location = googleAuthUrl({
    clientId: config.clientId,
    redirectUri: callbackUrl(url),
    state,
    nonce,
    codeChallenge: await sha256Base64Url(verifier),
  });
  return withCookies(
    new Response(null, {
      status: 302,
      headers: { location, "cache-control": "no-store" },
    }),
    [flow],
  );
}

/**
 * `GET /api/auth/google/callback`: Google's answer. Checks the flow cookie's state, trades the code
 * for the ID token, accepts only `ALLOWED_EMAIL`, makes or finds the user and starts a session.
 */
async function googleCallback(call: Call): Promise<Response> {
  const { request, url, config, clock, store, ids } = call;
  const done = clearCookie(GOOGLE_FLOW_COOKIE);
  const flow = await openFlow(
    config.sessionSecret,
    request,
    GOOGLE_FLOW_COOKIE,
    clock.now(),
  );
  const state = url.searchParams.get("state");
  if (!flow || !state || state !== flow.state) {
    return toSignInPage(url, [done], "expired");
  }
  const code = url.searchParams.get("code");
  if (!code) return toSignInPage(url, [done], "google_cancelled");

  let identity;
  try {
    const tokens = await exchangeCode(call.fetch, {
      clientId: config.clientId,
      clientSecret: config.clientSecret,
      code,
      codeVerifier: flow.verifier!,
      redirectUri: callbackUrl(url),
    });
    identity = readIdToken(tokens.idToken, {
      clientId: config.clientId,
      nonce: flow.nonce!,
      now: clock.now(),
    });
    identity = await withProfile(call.fetch, identity, tokens.accessToken);
  } catch (error) {
    if (error instanceof GoogleSignInError) {
      return toSignInPage(url, [done], "google_failed");
    }
    throw error;
  }
  if (!isAllowedEmail(identity.email, config.allowedEmail)) {
    return toSignInPage(url, [done], "not_allowed");
  }

  const now = clock.now();
  const user = await store.signInWithGoogle({
    id: ids.newId(),
    googleSub: identity.sub,
    email: identity.email,
    createdAt: now,
    name: identity.name,
    pictureUrl: identity.picture,
  });
  const sessionCookie = await startSession(store, user.id, now);
  return toSignInPage(url, [done, sessionCookie]);
}

// --- Passkeys --------------------------------------------------------------------------------

/** The user this request's session signs in, or 401. */
async function requireUser({ session, request }: Call): Promise<string> {
  const userId = await session.userIdFor(request);
  if (!userId) throw new ApiError(401, "unauthorized");
  return userId;
}

/** `POST …/register/options`: options for a new passkey on this phone. */
async function registerOptions(call: Call): Promise<Response> {
  const { store, rpId, config, clock } = call;
  const userId = await requireUser(call);
  const user = await store.getUser(userId);
  if (!user) throw new ApiError(401, "unauthorized");
  const existing = await store.listPasskeys(userId);
  const options = await generateRegistrationOptions({
    rpName: RP_NAME,
    rpID: rpId,
    userName: user.email,
    userDisplayName: user.email,
    userID: new TextEncoder().encode(userId),
    attestationType: "none",
    excludeCredentials: existing.map((passkey) => ({
      id: passkey.credentialId,
      transports: passkey.transports,
    })),
    authenticatorSelection: { residentKey: "required", userVerification: "required" },
  });
  const flow = await sealFlow(
    config.sessionSecret,
    PASSKEY_FLOW_COOKIE,
    { purpose: "register", challenge: options.challenge, userId },
    clock.now(),
    PASSKEY_FLOW_TTL_MS,
  );
  return withCookies(json(options), [flow]);
}

/** `POST …/register/verify`: checks the phone's new credential and stores its public key. */
async function registerVerify(call: Call): Promise<Response> {
  const { request, url, store, rpId, config, clock } = call;
  const userId = await requireUser(call);
  const flow = await openFlow(
    config.sessionSecret,
    request,
    PASSKEY_FLOW_COOKIE,
    clock.now(),
  );
  if (!flow || flow.purpose !== "register" || flow.userId !== userId) {
    throw new ApiError(400, "challenge_expired");
  }
  const body = await readCredential(request);
  let verified;
  try {
    verified = await verifyRegistrationResponse({
      response: body as unknown as RegistrationResponseJSON,
      expectedChallenge: flow.challenge!,
      expectedOrigin: url.origin,
      expectedRPID: rpId,
      requireUserVerification: true,
    });
  } catch {
    throw passkeyFailed();
  }
  if (!verified.verified) throw passkeyFailed();
  const { credential } = verified.registrationInfo;
  const now = clock.now();
  const { created } = await store.addPasskey(userId, {
    credentialId: credential.id,
    userId,
    publicKey: toBase64Url(credential.publicKey),
    signCount: credential.counter,
    transports: credential.transports ?? [],
    createdAt: now,
    lastUsedAt: null,
  });
  if (!created) throw new ApiError(409, "passkey_exists");
  return withCookies(json({ registered: true }), [clearCookie(PASSKEY_FLOW_COOKIE)]);
}

/** `POST …/login/options`: options to sign in with any Ankr passkey on the phone. */
async function loginOptions({ rpId, config, clock }: Call): Promise<Response> {
  const options = await generateAuthenticationOptions({
    rpID: rpId,
    userVerification: "required",
  });
  const flow = await sealFlow(
    config.sessionSecret,
    PASSKEY_FLOW_COOKIE,
    { purpose: "login", challenge: options.challenge },
    clock.now(),
    PASSKEY_FLOW_TTL_MS,
  );
  return withCookies(json(options), [flow]);
}

/** `POST …/login/verify`: checks the passkey's signature and starts a session. */
async function loginVerify({
  request,
  url,
  store,
  rpId,
  config,
  clock,
}: Call): Promise<Response> {
  const flow = await openFlow(
    config.sessionSecret,
    request,
    PASSKEY_FLOW_COOKIE,
    clock.now(),
  );
  if (!flow || flow.purpose !== "login") throw new ApiError(400, "challenge_expired");
  const body = await readCredential(request);
  const passkey = await store.findPasskey(body.id);
  if (!passkey) throw passkeyFailed();
  // A discoverable passkey names its user; it must be the one the passkey was stored for.
  const userHandle = (body.response as { userHandle?: unknown }).userHandle;
  if (userHandle !== undefined && userHandle !== null) {
    const bytes = typeof userHandle === "string" ? fromBase64Url(userHandle) : null;
    if (!bytes || new TextDecoder().decode(bytes) !== passkey.userId)
      throw passkeyFailed();
  }
  const publicKey = fromBase64Url(passkey.publicKey);
  if (!publicKey) throw passkeyFailed();
  let verified;
  try {
    verified = await verifyAuthenticationResponse({
      response: body as unknown as AuthenticationResponseJSON,
      expectedChallenge: flow.challenge!,
      expectedOrigin: url.origin,
      expectedRPID: rpId,
      credential: {
        id: passkey.credentialId,
        publicKey: new Uint8Array(publicKey),
        counter: passkey.signCount,
        transports: passkey.transports,
      },
      requireUserVerification: true,
    });
  } catch {
    throw passkeyFailed();
  }
  if (!verified.verified) throw passkeyFailed();
  const now = clock.now();
  await store.touchPasskey(
    passkey.userId,
    passkey.credentialId,
    verified.authenticationInfo.newCounter,
    now,
  );
  const sessionCookie = await startSession(store, passkey.userId, now);
  return withCookies(json({ signedIn: true }), [
    clearCookie(PASSKEY_FLOW_COOKIE),
    sessionCookie,
  ]);
}

/** A WebAuthn credential body: an object with a string `id` and an object `response`. */
async function readCredential(
  request: Request,
): Promise<{ id: string; response: Record<string, unknown> }> {
  const body = await readJsonObject(request);
  if (typeof body.id !== "string" || body.id === "") {
    throw new ApiError(400, "invalid_request", { field: "id" });
  }
  if (typeof body.response !== "object" || body.response === null) {
    throw new ApiError(400, "invalid_request", { field: "response" });
  }
  return body as { id: string; response: Record<string, unknown> };
}

/** One answer for every failed passkey check, so a caller learns nothing about which part failed. */
function passkeyFailed(): ApiError {
  return new ApiError(401, "passkey_failed");
}

// --- Session ---------------------------------------------------------------------------------

/** `GET /api/auth/session`: whether the phone is signed in and has a passkey. */
async function sessionStatus({ session, request, store }: Call): Promise<Response> {
  const userId = await session.userIdFor(request);
  if (!userId) return json({ signedIn: false, hasPasskey: false });
  const passkeys = await store.listPasskeys(userId);
  return json({ signedIn: true, hasPasskey: passkeys.length > 0 });
}

/** `POST /api/auth/sign-out`: ends the session on this phone. Passkeys stay. */
async function signOut({ session, request }: Call): Promise<Response> {
  const cleared = await session.signOut(request);
  return withCookies(json({ signedIn: false }), [cleared]);
}
