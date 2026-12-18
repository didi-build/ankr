// Seam: the Worker's sign-in routes for the Flutter app (ADR 0029), as handlers on the memory auth
// store (integration of auth-routes, google.ts, flow values and sessions; no network). Google's key
// set and ID tokens are made here with a test RSA key; passkeys come from the software
// authenticator with the app's `android:apk-key-hash` origin.

import { webcrypto } from "node:crypto";
import { beforeEach, describe, expect, it } from "vitest";

import { MemoryAuthStore } from "../src/adapters/memory/auth-store.ts";
import {
  APP_ORIGIN,
  APP_KEY_FINGERPRINT,
  appOrigin,
} from "../src/worker/app-origin.ts";
import { createAuthRoutes, type AuthSecrets } from "../src/worker/auth-routes.ts";
import { forgetGoogleKeys, GOOGLE_CERTS_URL } from "../src/worker/google.ts";
import { SessionAuthenticator } from "../src/worker/session.ts";
import { SoftPasskey } from "./soft-authenticator.ts";

const T0 = Date.parse("2026-12-18T15:00:00Z");
const CLIENT_ID = "web-client.apps.googleusercontent.com";
const SECRETS: Required<AuthSecrets> = {
  GOOGLE_CLIENT_ID: CLIENT_ID,
  GOOGLE_CLIENT_SECRET: "test-client-secret",
  SESSION_SECRET: "test-session-secret-0123456789abcdef",
  ALLOWED_EMAIL: "didi@example.test",
};
const b64url = (data: Uint8Array | string) =>
  Buffer.from(typeof data === "string" ? data : data).toString("base64url");

/** A Google stand-in: an RSA key published as a JWKS, and ID tokens signed with it. */
async function fakeGoogle() {
  const make = () =>
    webcrypto.subtle.generateKey(
      {
        name: "RSASSA-PKCS1-v1_5",
        modulusLength: 2048,
        publicExponent: new Uint8Array([1, 0, 1]),
        hash: "SHA-256",
      },
      true,
      ["sign", "verify"],
    );
  const keys = new Map([["k1", await make()]]);
  let certFetches = 0;
  const fetch = (async (input: RequestInfo | URL) => {
    if (String(input) !== GOOGLE_CERTS_URL)
      throw new Error(`unexpected ${String(input)}`);
    certFetches += 1;
    const list = await Promise.all(
      [...keys].map(async ([kid, pair]) => ({
        kid,
        alg: "RS256",
        use: "sig",
        ...(await webcrypto.subtle.exportKey("jwk", pair.publicKey)),
      })),
    );
    return new Response(JSON.stringify({ keys: list }));
  }) as typeof globalThis.fetch;
  const idToken = async (claims: Record<string, unknown>, kid = "k1") => {
    const header = b64url(JSON.stringify({ alg: "RS256", kid, typ: "JWT" }));
    const payload = b64url(JSON.stringify(claims));
    const signature = await webcrypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      keys.get(kid)!.privateKey,
      new TextEncoder().encode(`${header}.${payload}`),
    );
    return `${header}.${payload}.${b64url(new Uint8Array(signature))}`;
  };
  return {
    fetch,
    idToken,
    rotate: async (kid: string) => keys.set(kid, await make()),
    certFetches: () => certFetches,
  };
}

const claimsFor = (nonce: string, overrides: Record<string, unknown> = {}) => ({
  iss: "https://accounts.google.com",
  aud: CLIENT_ID,
  sub: "google-sub-1",
  email: "Didi@example.test",
  email_verified: true,
  name: "Didi",
  exp: Math.floor(T0 / 1000) + 3600,
  nonce,
  ...overrides,
});

async function setup() {
  const store = new MemoryAuthStore();
  let now = T0;
  const clock = { now: () => now };
  const google = await fakeGoogle();
  let n = 0;
  const call = async (path: string, body: unknown = {}, token?: string) => {
    const session = new SessionAuthenticator(store, clock);
    const routes = createAuthRoutes({
      store,
      clock,
      ids: { newId: () => `id-${(n += 1)}` },
      secrets: SECRETS,
      session,
      fetch: google.fetch,
    });
    const answer = await routes(
      new Request(`https://ankr.didi.build${path}`, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          ...(token ? { authorization: `Bearer ${token}` } : {}),
        },
        body: JSON.stringify(body),
      }),
    );
    return {
      status: answer.status,
      // Answers are read loosely here; each test checks the fields it needs.
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
      body: (await answer.json()) as Record<string, any>,
      answer,
    };
  };
  const whoIs = (token: string) =>
    new SessionAuthenticator(store, clock).userIdFor(
      new Request("https://ankr.didi.build/api/days", {
        headers: { authorization: `Bearer ${token}` },
      }),
    );
  /** The whole Google sign-in, as the app does it. */
  const googleSignIn = async (
    overrides: Record<string, unknown> = {},
    extra: Record<string, unknown> = {},
  ) => {
    const start = await call("/api/auth/app/google/options");
    const idToken = await google.idToken(claimsFor(start.body.nonce, overrides));
    return call("/api/auth/app/google", { idToken, flow: start.body.flow, ...extra });
  };
  return { store, call, google, whoIs, googleSignIn, setNow: (t: number) => (now = t) };
}

beforeEach(() => forgetGoogleKeys());

describe("app origin", () => {
  it("is the base64url SHA-256 of the signing certificate, as Credential Manager writes it", () => {
    expect(APP_ORIGIN).toBe(appOrigin(APP_KEY_FINGERPRINT));
    expect(APP_ORIGIN).toMatch(/^android:apk-key-hash:[A-Za-z0-9_-]{43}$/);
    expect(appOrigin("00:01:FF")).toBe("android:apk-key-hash:AAH_");
  });
});

describe("Google sign-in from the app", () => {
  it("answers a session token that works as a bearer token, with no cookie", async () => {
    const { googleSignIn, whoIs } = await setup();
    const answer = await googleSignIn();
    expect(answer.status).toBe(200);
    expect(answer.answer.headers.get("set-cookie")).toBeNull();
    expect(answer.body).toEqual({ token: expect.any(String), hasPasskey: false });
    expect(await whoIs(answer.body.token)).toBe("id-1");
  });

  it("tells the app which Google client to ask for, with a fresh nonce each time", async () => {
    const { call } = await setup();
    const one = await call("/api/auth/app/google/options");
    const two = await call("/api/auth/app/google/options");
    expect(one.body).toEqual({
      clientId: CLIENT_ID,
      nonce: expect.any(String),
      flow: expect.any(String),
    });
    expect(one.body.nonce).not.toBe(two.body.nonce);
  });

  it("keeps the same user as the web sign-in for the same Google account", async () => {
    const { googleSignIn, whoIs } = await setup();
    const first = await googleSignIn();
    const second = await googleSignIn();
    expect(await whoIs(second.body.token)).toBe(await whoIs(first.body.token));
  });

  it("takes the phone's Google photo only when the token has none, and only from Google", async () => {
    const { googleSignIn, store } = await setup();
    const phonePhoto = "https://lh3.googleusercontent.com/a/from-phone";
    await googleSignIn(
      { picture: undefined },
      { pictureUrl: "https://example.test/me.jpg" },
    );
    expect((await store.getUser("id-1"))?.pictureUrl).toBeNull();
    await googleSignIn({ picture: undefined }, { pictureUrl: phonePhoto });
    expect((await store.getUser("id-1"))?.pictureUrl).toBe(phonePhoto);
    await googleSignIn({ picture: undefined });
    expect((await store.getUser("id-1"))?.pictureUrl).toBe(phonePhoto);
    await googleSignIn(
      { picture: "https://lh3.googleusercontent.com/a/token" },
      { pictureUrl: phonePhoto },
    );
    expect((await store.getUser("id-1"))?.pictureUrl).toBe(
      "https://lh3.googleusercontent.com/a/token",
    );
  });

  it("refuses any other email", async () => {
    const { googleSignIn } = await setup();
    const answer = await googleSignIn({ email: "someone@example.test" });
    expect(answer.status).toBe(403);
    expect(answer.body).toEqual({ error: "not_allowed" });
  });

  it("refuses a token for another nonce, audience, or past its expiry", async () => {
    const { googleSignIn } = await setup();
    for (const overrides of [
      { nonce: "other" },
      { aud: "someone-else" },
      { exp: Math.floor(T0 / 1000) - 1 },
      { email_verified: false },
    ]) {
      const answer = await googleSignIn(overrides);
      expect(answer.status, JSON.stringify(overrides)).toBe(401);
      expect(answer.body).toEqual({ error: "google_failed" });
    }
  });

  it("refuses a token whose signature doesn't verify", async () => {
    const { call, google } = await setup();
    const start = await call("/api/auth/app/google/options");
    const good = await google.idToken(claimsFor(start.body.nonce));
    const [header, , signature] = good.split(".");
    const forged = `${header}.${b64url(JSON.stringify(claimsFor(start.body.nonce, { sub: "x" })))}.${signature}`;
    const answer = await call("/api/auth/app/google", {
      idToken: forged,
      flow: start.body.flow,
    });
    expect(answer.status).toBe(401);
  });

  it("fetches Google's keys again once for a key it hasn't seen, then caches them", async () => {
    const { googleSignIn, call, google } = await setup();
    await googleSignIn();
    await googleSignIn();
    expect(google.certFetches()).toBe(1);
    await google.rotate("k2");
    const start = await call("/api/auth/app/google/options");
    const idToken = await google.idToken(claimsFor(start.body.nonce), "k2");
    const answer = await call("/api/auth/app/google", {
      idToken,
      flow: start.body.flow,
    });
    expect(answer.status).toBe(200);
    expect(google.certFetches()).toBe(2);
  });

  it("answers expired for a missing, forged or out-of-date flow", async () => {
    const { call, google, setNow } = await setup();
    const start = await call("/api/auth/app/google/options");
    const idToken = await google.idToken(claimsFor(start.body.nonce));
    expect((await call("/api/auth/app/google", { idToken })).status).toBe(400);
    expect(
      (await call("/api/auth/app/google", { idToken, flow: `${start.body.flow}x` }))
        .status,
    ).toBe(400);
    setNow(T0 + 11 * 60 * 1000);
    expect(
      (await call("/api/auth/app/google", { idToken, flow: start.body.flow })).status,
    ).toBe(400);
  });

  it("won't take a passkey challenge's flow in place of the Google one", async () => {
    const { call, google } = await setup();
    const passkeyStart = await call("/api/auth/app/passkey/login/options");
    const idToken = await google.idToken(claimsFor("whatever"));
    const answer = await call("/api/auth/app/google", {
      idToken,
      flow: passkeyStart.body.flow,
    });
    expect(answer.status).toBe(400);
  });
});

describe("passkeys from the app", () => {
  async function withPasskey(origin = APP_ORIGIN) {
    const harness = await setup();
    const { token } = (await harness.googleSignIn()).body;
    const passkey = new SoftPasskey({ rpId: "ankr.didi.build", origin });
    const start = await harness.call(
      "/api/auth/app/passkey/register/options",
      {},
      token,
    );
    const verify = await harness.call(
      "/api/auth/app/passkey/register/verify",
      { flow: start.body.flow, credential: await passkey.register(start.body.options) },
      token,
    );
    return { ...harness, token, passkey, verify };
  }

  it("adds a passkey made in the app, bound to ankr.didi.build", async () => {
    const { verify, store } = await withPasskey();
    expect(verify.status).toBe(200);
    expect(verify.body).toEqual({ registered: true });
    expect(await store.listPasskeys("id-1")).toHaveLength(1);
  });

  it("needs a session to add one", async () => {
    const { call } = await setup();
    expect((await call("/api/auth/app/passkey/register/options")).status).toBe(401);
  });

  it("signs in with it and answers a new token", async () => {
    const { call, passkey, whoIs } = await withPasskey();
    const start = await call("/api/auth/app/passkey/login/options");
    expect(start.body.options.rpId).toBe("ankr.didi.build");
    const answer = await call("/api/auth/app/passkey/login/verify", {
      flow: start.body.flow,
      credential: await passkey.signIn(start.body.options),
    });
    expect(answer.status).toBe(200);
    expect(await whoIs(answer.body.token)).toBe("id-1");
  });

  it("refuses a registration whose client data names a website, on the app route", async () => {
    const { verify, store } = await withPasskey("https://ankr.didi.build");
    expect(verify.status).toBe(401);
    expect(await store.listPasskeys("id-1")).toHaveLength(0);
  });

  it("refuses an assertion made for a website origin on the app route", async () => {
    const { call, passkey } = await withPasskey();
    const start = await call("/api/auth/app/passkey/login/options");
    passkey.options.origin = "https://ankr.didi.build";
    const answer = await call("/api/auth/app/passkey/login/verify", {
      flow: start.body.flow,
      credential: await passkey.signIn(start.body.options),
    });
    expect(answer.status).toBe(401);
    expect(answer.body).toEqual({ error: "passkey_failed" });
  });

  it("refuses a sign-in without its flow, or with a registration flow", async () => {
    const { call, passkey, token } = await withPasskey();
    const start = await call("/api/auth/app/passkey/login/options");
    const credential = await passkey.signIn(start.body.options);
    expect(
      (await call("/api/auth/app/passkey/login/verify", { credential })).status,
    ).toBe(400);
    const register = await call("/api/auth/app/passkey/register/options", {}, token);
    expect(
      (
        await call("/api/auth/app/passkey/login/verify", {
          flow: register.body.flow,
          credential,
        })
      ).status,
    ).toBe(400);
  });
});
