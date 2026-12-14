# 0018. Check passkeys with SimpleWebAuthn and carry sign-in steps in signed cookies

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0012](./0012-google-once-then-passkeys.md), [0013](./0013-multi-user-ready-single-allowed-email.md)

## Context

[ADR 0012](./0012-google-once-then-passkeys.md) leaves three details to the sign-in ticket: which library checks WebAuthn, where a sign-in step keeps its state between two requests (Google's `state` and PKCE verifier, a passkey challenge), and how the Worker checks Google's ID token. The Worker runs on Cloudflare Workers with no `nodejs_compat` flag, and Ankr wants no new table or binding for short-lived state.

## Decision

1. **WebAuthn library:** `@simplewebauthn/server` in the Worker and `@simplewebauthn/browser` on the phone, pinned to the same version. Registration asks for a resident key (a discoverable passkey) and user verification (the fingerprint or screen lock), with attestation `none`. Sign-in is usernameless: the phone offers any Ankr passkey and the Worker finds it by credential id.
2. **Relying party:** `ankr.didi.build` ([ADR 0008](./0008-staging-is-the-real-app.md)), with `localhost` accepted for `wrangler dev`. The sign-in routes answer 404 on any other host.
3. **Flow state in signed cookies:** each step's state travels in a short-lived `__Host-` cookie (HttpOnly, Secure, SameSite=Lax) whose value is the state plus an HMAC-SHA256 under the `SESSION_SECRET` secret. The MAC covers the cookie's name, so one step's cookie can't stand in for another's. Google's lasts 10 minutes, a passkey challenge 5, and each is cleared once used.
4. **Google's ID token:** the Worker receives it straight from Google's token endpoint over TLS, authenticated with the client secret, so it checks the claims (issuer, audience, expiry, nonce, `email_verified`) and not the signature, as OpenID Connect Core 3.1.3.7 allows. Only `sub` and `email` are kept.
5. **Sign-in routes added beyond ADR 0012:** `GET /api/auth/session` (`{ signedIn, hasPasskey }`, for the sign-in screen) and `POST /api/auth/sign-out` (ends the session on this phone; passkeys stay).

## Reasons

- SimpleWebAuthn is the most used TypeScript WebAuthn library, is maintained, uses Web Crypto (so it runs on Workers without Node APIs), and ships a matching browser half. Hand-written CBOR and signature parsing is the code ADR 0012 rules out.
- Signed cookies need no table, no cleanup job and no binding, and expire on their own. A table would add personal-data-free rows that still need purging.
- Fetching Google's signing keys on every sign-in adds a network call and key caching for no extra safety when the token comes from Google's own endpoint over TLS.

## Consequences

- A passkey whose counter stays 0 (common on Android) can't be checked for clones by its counter; a replayed sign-in would also need the 5-minute HttpOnly challenge cookie.
- Changing `SESSION_SECRET` voids only sign-ins in progress; sessions are stored hashes and are unaffected.
- Handler tests run the real WebAuthn checks on fixtures from a software passkey (`test/soft-authenticator.ts`), so a library upgrade that changes behaviour fails `npm run check`.
