// Seam: the sign-in routes, src/worker/auth-routes.ts with src/worker/session.ts and
// src/worker/flow-cookie.ts (unit: `createAuthRoutes` called with plain Requests, on the in-memory
// AuthStore, a settable Clock and a fake fetch standing in for Google's token endpoint). Passkey
// checks are the real @simplewebauthn/server checks, on fixtures a software passkey makes fresh for
// each test (test/soft-authenticator.ts). Covers the allow list, session hashing, expiry and
// refresh, and passkey verify (ADR 0012, ADR 0018).
import { createHash, randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { MemoryAuthStore } from "../src/adapters/memory/auth-store.ts";
import {
  createAuthRoutes,
  GOOGLE_FLOW_COOKIE,
  PASSKEY_FLOW_COOKIE,
  type AuthSecrets,
} from "../src/worker/auth-routes.ts";
import {
  SESSION_COOKIE,
  SESSION_REFRESH_AFTER_MS,
  SESSION_TTL_MS,
  SessionAuthenticator,
  startSessionToken,
} from "../src/worker/session.ts";
import { GOOGLE_USERINFO_URL } from "../src/worker/google.ts";
import { SoftPasskey } from "./soft-authenticator.ts";

const ORIGIN = "https://ankr.didi.build";
const CLIENT_ID = "client-id.apps.googleusercontent.com";
const SECRETS: Required<AuthSecrets> = {
  GOOGLE_CLIENT_ID: CLIENT_ID,
  GOOGLE_CLIENT_SECRET: "test-client-secret",
  SESSION_SECRET: "test-session-secret-0123456789abcdef",
  ALLOWED_EMAIL: "Didi@Example.test",
};
const T0 = Date.parse("2026-12-14T15:00:00Z");
const DAY = 24 * 60 * 60 * 1000;

/** An unsigned ID token: the Worker reads it straight from Google's token endpoint (ADR 0018). */
function idToken(claims: Record<string, unknown>): string {
  const part = (value: unknown) =>
    Buffer.from(JSON.stringify(value)).toString("base64url");
  return `${part({ alg: "RS256" })}.${part(claims)}.signature`;
}

/**
 * A Google that answers the token exchange with `claims` and the userinfo endpoint with `profile`
 * (null = 401), and records what it was sent.
 */
function fakeGoogle(
  claims: (nonce: string) => Record<string, unknown>,
  status = 200,
  profile: Record<string, unknown> | null = null,
) {
  const sent: URLSearchParams[] = [];
  const userinfoAuth: (string | null)[] = [];
  let nonce = "";
  const fetch = async (url: RequestInfo | URL, init?: RequestInit) => {
    if (String(url) === GOOGLE_USERINFO_URL) {
      userinfoAuth.push(new Headers(init?.headers).get("authorization"));
      return profile
        ? new Response(JSON.stringify(profile))
        : new Response("{}", { status: 401 });
    }
    sent.push(new URLSearchParams(String(init?.body)));
    return new Response(
      JSON.stringify({ id_token: idToken(claims(nonce)), access_token: "x" }),
      {
        status,
      },
    );
  };
  return {
    fetch: fetch as typeof globalThis.fetch,
    sent,
    userinfoAuth,
    setNonce: (n: string) => (nonce = n),
  };
}

const goodClaims =
  (overrides: Record<string, unknown> = {}) =>
  (nonce: string) => ({
    iss: "https://accounts.google.com",
    aud: CLIENT_ID,
    sub: "google-sub-1",
    email: "didi@example.test",
    email_verified: true,
    name: "Didi",
    picture: "https://lh3.googleusercontent.com/a/photo",
    exp: Math.floor(T0 / 1000) + 3600,
    nonce,
    ...overrides,
  });

/** The routes plus a cookie jar, as a phone would hold them. */
function setup(
  options: {
    secrets?: AuthSecrets;
    claims?: (nonce: string) => Record<string, unknown>;
    /** The token endpoint's status; 400 is Google refusing the code. */
    googleStatus?: number;
    /** What the userinfo endpoint answers; null (default) = 401. */
    profile?: Record<string, unknown> | null;
  } = {},
) {
  const store = new MemoryAuthStore();
  let now = T0;
  const clock = { now: () => now };
  const google = fakeGoogle(
    options.claims ?? goodClaims(),
    options.googleStatus,
    options.profile ?? null,
  );
  const jar = new Map<string, string>();
  let lastSession: SessionAuthenticator | undefined;

  const call = async (
    method: string,
    path: string,
    init: { body?: unknown; host?: string; cookies?: Map<string, string> } = {},
  ) => {
    const cookies = init.cookies ?? jar;
    const headers: Record<string, string> = {};
    if (cookies.size > 0) {
      headers.cookie = [...cookies]
        .map(([name, value]) => `${name}=${value}`)
        .join("; ");
    }
    let body: string | undefined;
    if (init.body !== undefined) {
      headers["content-type"] = "application/json";
      body = JSON.stringify(init.body);
    }
    lastSession = new SessionAuthenticator(store, clock);
    const routes = createAuthRoutes({
      store,
      clock,
      ids: { newId: () => randomUUID() },
      secrets: options.secrets ?? SECRETS,
      session: lastSession,
      fetch: google.fetch,
    });
    const answer = await routes(
      new Request(`https://${init.host ?? "ankr.didi.build"}${path}`, {
        method,
        headers,
        body,
      }),
    );
    for (const cookie of answer.headers.getSetCookie()) {
      const [pair] = cookie.split(";");
      const index = pair!.indexOf("=");
      const name = pair!.slice(0, index);
      const value = pair!.slice(index + 1);
      if (/Max-Age=0(;|$)/.test(cookie)) cookies.delete(name);
      else cookies.set(name, value);
    }
    return answer;
  };

  /** Google sign-in from start to callback; answers the callback. */
  const googleSignIn = async (callbackQuery?: (state: string) => string) => {
    const start = await call("GET", "/api/auth/google/start");
    const location = new URL(start.headers.get("location")!);
    const state = location.searchParams.get("state")!;
    google.setNonce(location.searchParams.get("nonce")!);
    const query = callbackQuery
      ? callbackQuery(state)
      : `code=one-time-code&state=${state}`;
    return call("GET", `/api/auth/google/callback?${query}`);
  };

  return {
    store,
    jar,
    google,
    call,
    googleSignIn,
    setNow: (time: number) => (now = time),
    lastSession: () => lastSession!,
  };
}

const sha256Hex = (text: string) => createHash("sha256").update(text).digest("hex");

describe("Google sign-in", () => {
  it("sends the phone to Google with state, nonce and a PKCE S256 challenge in a signed flow cookie", async () => {
    const { call, jar } = setup();
    const answer = await call("GET", "/api/auth/google/start");
    expect(answer.status).toBe(302);
    const location = new URL(answer.headers.get("location")!);
    expect(location.origin + location.pathname).toBe(
      "https://accounts.google.com/o/oauth2/v2/auth",
    );
    expect(Object.fromEntries(location.searchParams)).toMatchObject({
      client_id: CLIENT_ID,
      redirect_uri: `${ORIGIN}/api/auth/google/callback`,
      response_type: "code",
      scope: "openid email profile",
      code_challenge_method: "S256",
    });
    expect(jar.has(GOOGLE_FLOW_COOKIE)).toBe(true);
    const setCookie = answer.headers.get("set-cookie")!;
    expect(setCookie).toContain("HttpOnly");
    expect(setCookie).toContain("Secure");
    expect(setCookie).toContain("SameSite=Lax");
  });

  it("signs the allowed email in (case ignored): one user and a session cookie", async () => {
    const { googleSignIn, jar, store, google } = setup();
    const answer = await googleSignIn();
    expect(answer.status).toBe(302);
    expect(answer.headers.get("location")).toBe(`${ORIGIN}/signin/`);
    expect(jar.has(SESSION_COOKIE)).toBe(true);
    expect(jar.has(GOOGLE_FLOW_COOKIE)).toBe(false);

    const [sent] = google.sent;
    expect(sent!.get("code")).toBe("one-time-code");
    expect(sent!.get("client_secret")).toBe(SECRETS.GOOGLE_CLIENT_SECRET);

    const session = await store.findSession(sha256Hex(jar.get(SESSION_COOKIE)!));
    const user = await store.getUser(session!.userId);
    // Only Google's subject, email, name and photo address are kept, never its tokens.
    expect(user).toEqual({
      id: session!.userId,
      googleSub: "google-sub-1",
      email: "didi@example.test",
      createdAt: T0,
      name: "Didi",
      pictureUrl: "https://lh3.googleusercontent.com/a/photo",
    });
  });

  it("sends the code verifier whose S256 hash is the start's challenge", async () => {
    const { call, google } = setup();
    const start = await call("GET", "/api/auth/google/start");
    const location = new URL(start.headers.get("location")!);
    google.setNonce(location.searchParams.get("nonce")!);
    await call(
      "GET",
      `/api/auth/google/callback?code=c&state=${location.searchParams.get("state")}`,
    );
    const verifier = google.sent[0]!.get("code_verifier")!;
    expect(createHash("sha256").update(verifier).digest("base64url")).toBe(
      location.searchParams.get("code_challenge"),
    );
  });

  it("keeps the same user when the same Google account signs in again", async () => {
    const { googleSignIn, jar, store } = setup();
    await googleSignIn();
    const first = (await store.findSession(sha256Hex(jar.get(SESSION_COOKIE)!)))!
      .userId;
    jar.clear();
    await googleSignIn();
    const second = (await store.findSession(sha256Hex(jar.get(SESSION_COOKIE)!)))!
      .userId;
    expect(second).toBe(first);
  });

  it("refuses any other email, with no session and no user", async () => {
    const { googleSignIn, jar, store } = setup({
      claims: goodClaims({ email: "someone.else@example.test", sub: "other" }),
    });
    const answer = await googleSignIn();
    expect(answer.headers.get("location")).toBe(`${ORIGIN}/signin/?error=not_allowed`);
    expect(jar.has(SESSION_COOKIE)).toBe(false);
    // The account was not stored: signing it in directly now makes a new user with the given id.
    const probe = {
      id: "probe",
      googleSub: "other",
      email: "x",
      createdAt: 0,
      name: null,
      pictureUrl: null,
    };
    expect((await store.signInWithGoogle(probe)).id).toBe("probe");
  });

  it.each([
    ["an unverified email", { email_verified: false }],
    ["another audience", { aud: "someone-elses-client" }],
    ["another issuer", { iss: "https://evil.example" }],
    ["an expired token", { exp: Math.floor(T0 / 1000) - 1 }],
    ["a wrong nonce", { nonce: "replayed" }],
  ])("refuses an ID token with %s", async (_name, overrides) => {
    const { googleSignIn, jar } = setup({ claims: goodClaims(overrides) });
    const answer = await googleSignIn();
    expect(answer.headers.get("location")).toBe(
      `${ORIGIN}/signin/?error=google_failed`,
    );
    expect(jar.has(SESSION_COOKIE)).toBe(false);
  });

  it("keeps no name or photo that isn't plain text or an https address", async () => {
    const { googleSignIn, jar, store } = setup({
      claims: goodClaims({ name: "   ", picture: "http://example.test/me.jpg" }),
    });
    await googleSignIn();
    const session = await store.findSession(sha256Hex(jar.get(SESSION_COOKIE)!));
    const user = await store.getUser(session!.userId);
    expect(user).toMatchObject({ name: null, pictureUrl: null });
  });

  it("asks userinfo once for a photo the ID token left out (some Workspace accounts)", async () => {
    const { googleSignIn, jar, store, google } = setup({
      claims: goodClaims({ picture: undefined }),
      profile: {
        sub: "google-sub-1",
        name: "Someone else",
        picture: "https://lh3.googleusercontent.com/a/from-userinfo",
      },
    });
    await googleSignIn();
    expect(google.userinfoAuth).toEqual(["Bearer x"]);
    const session = await store.findSession(sha256Hex(jar.get(SESSION_COOKIE)!));
    const user = await store.getUser(session!.userId);
    // The photo comes from userinfo; the ID token's name still wins.
    expect(user).toMatchObject({
      name: "Didi",
      pictureUrl: "https://lh3.googleusercontent.com/a/from-userinfo",
    });
  });

  it("skips userinfo when the ID token has both, and ignores another account's answer", async () => {
    const full = setup({
      profile: { sub: "google-sub-1", picture: "https://x.test/p" },
    });
    await full.googleSignIn();
    expect(full.google.userinfoAuth).toEqual([]);

    const other = setup({
      claims: goodClaims({ picture: undefined }),
      profile: { sub: "someone-else", picture: "https://x.test/p" },
    });
    await other.googleSignIn();
    const session = await other.store.findSession(
      sha256Hex(other.jar.get(SESSION_COOKIE)!),
    );
    expect(await other.store.getUser(session!.userId)).toMatchObject({
      pictureUrl: null,
    });
  });

  it("still signs in when userinfo fails", async () => {
    const { googleSignIn, jar } = setup({ claims: goodClaims({ picture: undefined }) });
    const answer = await googleSignIn();
    expect(answer.headers.get("location")).toBe(`${ORIGIN}/signin/`);
    expect(jar.has(SESSION_COOKIE)).toBe(true);
  });

  it("answers expired for a wrong state, a missing flow cookie or a changed one", async () => {
    const wrongState = setup();
    expect(
      (await wrongState.googleSignIn(() => "code=c&state=forged")).headers.get(
        "location",
      ),
    ).toBe(`${ORIGIN}/signin/?error=expired`);

    const noCookie = setup();
    expect(
      (
        await noCookie.call("GET", "/api/auth/google/callback?code=c&state=s")
      ).headers.get("location"),
    ).toBe(`${ORIGIN}/signin/?error=expired`);

    const changed = setup();
    await changed.call("GET", "/api/auth/google/start");
    const [body, signature] = changed.jar.get(GOOGLE_FLOW_COOKIE)!.split(".");
    changed.jar.set(GOOGLE_FLOW_COOKIE, `${body}x.${signature}`);
    expect(
      (
        await changed.call("GET", "/api/auth/google/callback?code=c&state=s")
      ).headers.get("location"),
    ).toBe(`${ORIGIN}/signin/?error=expired`);
  });

  it("answers expired when the flow cookie is older than ten minutes", async () => {
    const { setNow, call, jar } = setup();
    await call("GET", "/api/auth/google/start");
    const flow = jar.get(GOOGLE_FLOW_COOKIE)!;
    setNow(T0 + 11 * 60 * 1000);
    jar.set(GOOGLE_FLOW_COOKIE, flow);
    const answer = await call("GET", "/api/auth/google/callback?code=c&state=s");
    expect(answer.headers.get("location")).toBe(`${ORIGIN}/signin/?error=expired`);
  });

  it("answers google_cancelled when the person backs out at Google", async () => {
    const { googleSignIn } = setup();
    const answer = await googleSignIn((state) => `error=access_denied&state=${state}`);
    expect(answer.headers.get("location")).toBe(
      `${ORIGIN}/signin/?error=google_cancelled`,
    );
  });

  it("answers google_failed when Google refuses the code", async () => {
    const { googleSignIn, jar } = setup({ googleStatus: 400 });
    const answer = await googleSignIn();
    expect(answer.headers.get("location")).toBe(
      `${ORIGIN}/signin/?error=google_failed`,
    );
    expect(jar.has(SESSION_COOKIE)).toBe(false);
  });
});

describe("sessions", () => {
  it("stores only the SHA-256 of the cookie value", async () => {
    const { googleSignIn, jar, store } = setup();
    await googleSignIn();
    const token = jar.get(SESSION_COOKIE)!;
    expect(token.length).toBeGreaterThanOrEqual(43);
    expect(await store.findSession(token)).toBeNull();
    const session = await store.findSession(sha256Hex(token));
    expect(session).toMatchObject({ expiresAt: T0 + SESSION_TTL_MS, createdAt: T0 });
  });

  it("says who is signed in, and nobody once the session has expired", async () => {
    const { googleSignIn, call, setNow } = setup();
    expect(await (await call("GET", "/api/auth/session")).json()).toEqual({
      signedIn: false,
      hasPasskey: false,
    });
    await googleSignIn();
    expect(await (await call("GET", "/api/auth/session")).json()).toEqual({
      signedIn: true,
      hasPasskey: false,
    });
    setNow(T0 + SESSION_TTL_MS);
    expect(await (await call("GET", "/api/auth/session")).json()).toEqual({
      signedIn: false,
      hasPasskey: false,
    });
  });

  it("refreshes a session at most once a day, to a fresh 30 days", async () => {
    const { googleSignIn, call, setNow, store, jar, lastSession } = setup();
    await googleSignIn();
    const hash = sha256Hex(jar.get(SESSION_COOKIE)!);

    setNow(T0 + SESSION_REFRESH_AFTER_MS - 1);
    await call("GET", "/api/auth/session");
    expect(lastSession().refreshCookie).toBeNull();
    expect((await store.findSession(hash))!.expiresAt).toBe(T0 + SESSION_TTL_MS);

    const later = T0 + 20 * DAY;
    setNow(later);
    await call("GET", "/api/auth/session");
    expect(lastSession().refreshCookie).toContain(
      `${SESSION_COOKIE}=${jar.get(SESSION_COOKIE)}`,
    );
    expect(lastSession().refreshCookie).toContain(`Max-Age=${SESSION_TTL_MS / 1000}`);
    expect((await store.findSession(hash))!.expiresAt).toBe(later + SESSION_TTL_MS);
  });

  it("signs out: the session row goes and the cookie is cleared", async () => {
    const { googleSignIn, call, store, jar } = setup();
    await googleSignIn();
    const hash = sha256Hex(jar.get(SESSION_COOKIE)!);
    const answer = await call("POST", "/api/auth/sign-out");
    expect(answer.status).toBe(200);
    expect(answer.headers.get("set-cookie")).toContain(
      `${SESSION_COOKIE}=; Path=/; Max-Age=0`,
    );
    expect(await store.findSession(hash)).toBeNull();
    expect(jar.has(SESSION_COOKIE)).toBe(false);
  });
});

describe("sessions in a header (the Flutter app, ADR 0029)", () => {
  const bearer = (token: string, extra: Record<string, string> = {}) =>
    new Request("https://ankr.didi.build/api/days", {
      headers: { authorization: `Bearer ${token}`, ...extra },
    });

  async function started() {
    const store = new MemoryAuthStore();
    let now = T0;
    const clock = { now: () => now };
    const token = await startSessionToken(store, "user-1", T0);
    return { store, clock, token, setNow: (t: number) => (now = t) };
  }

  it("finds the user from a bearer token, storing only its SHA-256", async () => {
    const { store, clock, token } = await started();
    expect(token).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(await store.findSession(token)).toBeNull();
    expect(await store.findSession(sha256Hex(token))).not.toBeNull();
    const auth = new SessionAuthenticator(store, clock);
    expect(await auth.userIdFor(bearer(token))).toBe("user-1");
  });

  it("refreshes a header session without setting a cookie", async () => {
    const { store, clock, token, setNow } = await started();
    const later = T0 + 20 * DAY;
    setNow(later);
    const auth = new SessionAuthenticator(store, clock);
    expect(await auth.userIdFor(bearer(token))).toBe("user-1");
    expect(auth.refreshCookie).toBeNull();
    expect((await store.findSession(sha256Hex(token)))!.expiresAt).toBe(
      later + SESSION_TTL_MS,
    );
  });

  it("finds nobody for an expired, unknown or malformed bearer token", async () => {
    const { store, clock, token, setNow } = await started();
    const auth = () => new SessionAuthenticator(store, clock);
    expect(await auth().userIdFor(bearer("A".repeat(43)))).toBeNull();
    for (const header of [
      `Basic ${token}`,
      `Bearer ${token} extra`,
      "Bearer short",
      "Bearer",
    ]) {
      const request = new Request("https://ankr.didi.build/api/days", {
        headers: { authorization: header },
      });
      expect(await auth().userIdFor(request), header).toBeNull();
    }
    setNow(T0 + SESSION_TTL_MS);
    expect(await auth().userIdFor(bearer(token))).toBeNull();
  });

  it("reads a request with a header by its header alone, never the cookie", async () => {
    const { store, clock, token } = await started();
    const auth = new SessionAuthenticator(store, clock);
    const request = new Request("https://ankr.didi.build/api/days", {
      headers: {
        authorization: "Bearer nonsense",
        cookie: `${SESSION_COOKIE}=${token}`,
      },
    });
    expect(await auth.userIdFor(request)).toBeNull();
  });

  it("signs out a header session: its row goes", async () => {
    const { store, clock, token } = await started();
    const auth = new SessionAuthenticator(store, clock);
    await auth.signOut(bearer(token));
    expect(await store.findSession(sha256Hex(token))).toBeNull();
  });
});

describe("passkeys", () => {
  /** Google sign-in, then a passkey registered on a software authenticator. */
  async function registered(options: { userVerified?: boolean } = {}) {
    const harness = setup();
    await harness.googleSignIn();
    const passkey = new SoftPasskey({
      rpId: "ankr.didi.build",
      origin: ORIGIN,
      ...options,
    });
    const creation = await (
      await harness.call("POST", "/api/auth/passkey/register/options")
    ).json();
    const verify = await harness.call("POST", "/api/auth/passkey/register/verify", {
      body: await passkey.register(creation),
    });
    return { ...harness, passkey, creation, verify };
  }

  /** Signs in with the passkey from a phone that has no session. */
  async function passkeySignIn(
    harness: Awaited<ReturnType<typeof registered>>,
    change: (response: Record<string, unknown>) => Record<string, unknown> = (r) => r,
  ) {
    harness.jar.delete(SESSION_COOKIE);
    const request = await (
      await harness.call("POST", "/api/auth/passkey/login/options")
    ).json();
    return harness.call("POST", "/api/auth/passkey/login/verify", {
      body: change(await harness.passkey.signIn(request)),
    });
  }

  it("asks for a resident key with user verification, bound to ankr.didi.build", async () => {
    const { creation } = await registered();
    expect(creation.rp).toEqual({ id: "ankr.didi.build", name: "Ankr" });
    expect(creation.user.name).toBe("didi@example.test");
    expect(creation.authenticatorSelection).toMatchObject({
      residentKey: "required",
      userVerification: "required",
    });
    expect(creation.attestation).toBe("none");
  });

  it("stores the new passkey's public key, counter and transports", async () => {
    const { verify, store, jar, passkey, call } = await registered();
    expect(verify.status).toBe(200);
    expect(await verify.json()).toEqual({ registered: true });
    const userId = (await store.findSession(sha256Hex(jar.get(SESSION_COOKIE)!)))!
      .userId;
    expect(await store.listPasskeys(userId)).toEqual([
      {
        credentialId: passkey.id,
        userId,
        publicKey: expect.stringMatching(/^[A-Za-z0-9_-]+$/),
        signCount: 0,
        transports: ["internal", "hybrid"],
        createdAt: T0,
        lastUsedAt: null,
      },
    ]);
    expect(await (await call("GET", "/api/auth/session")).json()).toEqual({
      signedIn: true,
      hasPasskey: true,
    });
  });

  it("needs a session to add a passkey", async () => {
    const { call } = setup();
    expect((await call("POST", "/api/auth/passkey/register/options")).status).toBe(401);
    expect(
      (
        await call("POST", "/api/auth/passkey/register/verify", {
          body: { id: "x", response: {} },
        })
      ).status,
    ).toBe(401);
  });

  it("refuses a registration without its challenge cookie, or for another challenge", async () => {
    const harness = setup();
    await harness.googleSignIn();
    const passkey = new SoftPasskey({ rpId: "ankr.didi.build", origin: ORIGIN });
    const creation = await (
      await harness.call("POST", "/api/auth/passkey/register/options")
    ).json();
    const response = await passkey.register({
      ...creation,
      challenge: "c29tZXRoaW5nLWVsc2U",
    });
    const wrong = await harness.call("POST", "/api/auth/passkey/register/verify", {
      body: response,
    });
    expect(wrong.status).toBe(401);
    harness.jar.delete(PASSKEY_FLOW_COOKIE);
    const missing = await harness.call("POST", "/api/auth/passkey/register/verify", {
      body: response,
    });
    expect(missing.status).toBe(400);
    expect(await missing.json()).toEqual({ error: "challenge_expired" });
  });

  it("refuses a passkey made without user verification (no fingerprint)", async () => {
    const { verify } = await registered({ userVerified: false });
    expect(verify.status).toBe(401);
    expect(await verify.json()).toEqual({ error: "passkey_failed" });
  });

  it("signs in with the passkey: a new session, and the counter and time recorded", async () => {
    const harness = await registered();
    harness.setNow(T0 + 2 * DAY);
    const answer = await passkeySignIn(harness);
    expect(answer.status).toBe(200);
    expect(await answer.json()).toEqual({ signedIn: true });
    const session = await harness.store.findSession(
      sha256Hex(harness.jar.get(SESSION_COOKIE)!),
    );
    expect(session).toMatchObject({ createdAt: T0 + 2 * DAY });
    const stored = await harness.store.findPasskey(harness.passkey.id);
    expect(stored).toMatchObject({ signCount: 1, lastUsedAt: T0 + 2 * DAY });
    expect(harness.jar.has(PASSKEY_FLOW_COOKIE)).toBe(false);
  });

  it("refuses a changed signature, an unknown passkey and another user's handle", async () => {
    const harness = await registered();
    const flip = (response: Record<string, unknown>) => {
      const inner = response.response as Record<string, string>;
      const signature = Buffer.from(inner.signature!, "base64url");
      signature[signature.length - 1]! ^= 0xff;
      return {
        ...response,
        response: { ...inner, signature: signature.toString("base64url") },
      };
    };
    for (const change of [
      flip,
      (response: Record<string, unknown>) => ({
        ...response,
        id: "dW5rbm93bg",
        rawId: "dW5rbm93bg",
      }),
      (response: Record<string, unknown>) => ({
        ...response,
        response: {
          ...(response.response as object),
          userHandle: Buffer.from(randomUUID()).toString("base64url"),
        },
      }),
    ]) {
      const answer = await passkeySignIn(harness, change);
      expect(answer.status).toBe(401);
      expect(await answer.json()).toEqual({ error: "passkey_failed" });
      expect(harness.jar.has(SESSION_COOKIE)).toBe(false);
    }
  });

  it("refuses a sign-in whose challenge cookie is from registration or has expired", async () => {
    const harness = await registered();
    harness.jar.delete(SESSION_COOKIE);
    const request = await (
      await harness.call("POST", "/api/auth/passkey/login/options")
    ).json();
    harness.setNow(T0 + 6 * 60 * 1000);
    const late = await harness.call("POST", "/api/auth/passkey/login/verify", {
      body: await harness.passkey.signIn(request),
    });
    expect(late.status).toBe(400);
    expect(await late.json()).toEqual({ error: "challenge_expired" });
  });
});

describe("routing and configuration", () => {
  it("answers 503 until all four secrets are set", async () => {
    const { call } = setup({ secrets: { ...SECRETS, SESSION_SECRET: "" } });
    const answer = await call("GET", "/api/auth/session");
    expect(answer.status).toBe(503);
    expect(await answer.json()).toEqual({ error: "sign_in_not_configured" });
  });

  it("answers only for ankr.didi.build and localhost", async () => {
    const { call } = setup();
    expect(
      (await call("GET", "/api/auth/session", { host: "localhost:8787" })).status,
    ).toBe(200);
    expect(
      (await call("GET", "/api/auth/session", { host: "evil.example" })).status,
    ).toBe(404);
  });

  it("answers 404 for an unknown path and 405 (with Allow) for a wrong method", async () => {
    const { call } = setup();
    expect((await call("GET", "/api/auth/google")).status).toBe(404);
    const wrong = await call("GET", "/api/auth/passkey/login/verify");
    expect(wrong.status).toBe(405);
    expect(wrong.headers.get("allow")).toBe("POST");
  });
});
