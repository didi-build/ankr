# 0012. Sign in with Google once, then with a passkey, on hashed session cookies

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0008](./0008-staging-is-the-real-app.md), [0013](./0013-multi-user-ready-single-allowed-email.md)

## Context

Didi wants a Google login the first time and phone biometrics after that, with no passwords. An installed web app on Android can use WebAuthn passkeys, which Chrome unlocks with the fingerprint or screen lock; it needs a fixed HTTPS domain ([ADR 0008](./0008-staging-is-the-real-app.md)).

## Decision

1. **First open on a phone:** Google sign-in with the OAuth code flow and PKCE (`/api/auth/google/start` and `/callback`). The Worker verifies the ID token and accepts only the account named in the `ALLOWED_EMAIL` secret. It keeps the Google subject ID and email, never Google's tokens.
2. **Right after:** the app offers "Use fingerprint next time" and registers a passkey for `ankr.didi.build`. D1 stores only the credential's public key, sign count and transports.
3. **Every later open:** a 30-day session cookie, refreshed on use, means most opens need no prompt. When it has expired, passkey sign-in starts a new session.
4. **Lost phone:** Google sign-in again, then register a new passkey.
5. **Sessions:** the cookie is `HttpOnly`, `Secure`, `SameSite=Lax`. D1 stores only a hash of its value (`sessions.id_hash`), so a leaked table can't sign anyone in.
6. **Secrets:** `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `SESSION_SECRET` and `ALLOWED_EMAIL` are listed by name in `src/worker/required-secrets.json` (added by the sign-in ticket) and set through Foreman's Set project secret form.
7. **Library:** WebAuthn checks use a small, well-known library rather than hand-written code: SimpleWebAuthn ([ADR 0018](./0018-simplewebauthn-and-signed-flow-cookies.md)).
8. Until sign-in landed (ticket 6), API work used a temporary dev-only auth guard; ticket 6 removed it.

## Reasons

- Google proves identity once without Ankr storing a password; passkeys then give a fingerprint sign-in whose private key never leaves the phone.
- Hashing session IDs and dropping Google tokens keeps the server holding nothing that can be replayed.
- An email allow list keeps v1 to one person while the data model is ready for more ([ADR 0013](./0013-multi-user-ready-single-allowed-email.md)).

## Consequences

- The Google OAuth client must list `https://ankr.didi.build/api/auth/google/callback`.
- Google is a subprocessor (email and subject ID at sign-in) and is listed in `docs/privacy/subprocessors.yml`.
- Expired sessions are purged by the retention rule ([ADR 0016](./0016-privacy-by-design-pipeda-on-nodrift.md)).
