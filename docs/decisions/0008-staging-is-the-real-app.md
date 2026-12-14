# 0008. Use the staging Worker at ankr.didi.build as the real app

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0007](./0007-worker-backend-and-staging-build.md), [0012](./0012-google-once-then-passkeys.md)

## Context

Launchpad gives a project only a staging environment: the `<slug>-staging` Worker at `https://<slug>.didi.build`, deployed by Foreman on each merge to main. Production is left to the owner. Ankr is a personal app for one person. Passkeys are bound to the domain they are registered on (the WebAuthn relying party ID), and the Google OAuth redirect URI is registered for one domain, so the app's address has to be fixed before sign-in is built.

## Decision

1. The app's slug is `ankr` and its display name is Ankr. Foreman made the repository, the staging Worker, the D1 database `ankr-staging` (binding `DB`) and the R2 bucket `ankr-staging` (binding `BUCKET`).
2. `https://ankr.didi.build`, the staging Worker, is the real app and its permanent address. Didi uses it day to day.
3. The passkey relying party ID is `ankr.didi.build`, and the Google OAuth redirect URI is `https://ankr.didi.build/api/auth/google/callback`.
4. There is no separate production environment. If one is wanted later, it gets its own decision record, including how passkeys move.

## Reasons

- A second environment would double the setup and cost for one user, with nothing to protect that staging doesn't already cover.
- Fixing the domain now avoids re-registering every passkey and changing the Google client later.
- Foreman already deploys, checks and holds secrets for the staging Worker.

## Consequences

- Every merge to main ships to the app Didi uses. Pull requests stay small and `preview-check` must pass before Foreman merges.
- Changing the domain later means every passkey must be registered again (Google sign-in, then a new passkey).
- Data in `ankr-staging` is real personal data and is covered by the data map and the privacy runbooks.
