# 0014. Precache the app shell and cache hashed build files for a year

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0007](./0007-worker-backend-and-staging-build.md), [0010](./0010-offline-first-with-phone-made-ids.md)

## Context

The app must open instantly and offline, and a new version must still reach the phone on the next open. Static files are served free by Cloudflare; only `/api/*` runs the Worker.

## Decision

1. **On the phone:** the service worker precaches the app shell (HTML, code, fonts, icons), so the app opens with no network.
2. **Hashed files:** Vite's content-hashed build files are served with `Cache-Control: public, max-age=31536000, immutable`, cached for a year at Cloudflare and on the phone.
3. **`index.html`:** always revalidated (`no-cache`), so a new deploy shows up on the next open.
4. **API responses:** day data is cached by the app for offline reads ([ADR 0010](./0010-offline-first-with-phone-made-ids.md)). Photos from `/api/photos/{photoId}` get long private caching (`private`, never shared caches), since a photo with a given ID never changes.
5. The service worker updates itself when `index.html` points at new hashed files.

## Reasons

- Content hashes make long caching safe: a changed file gets a new name.
- Revalidating only `index.html` keeps updates quick with one small request.
- Precaching the shell is what makes logging work in airplane mode.

## Consequences

- The cache headers are set in the offline-app ticket (9), through the static assets configuration, and checked there.
- A file that is not content-hashed must not get the long cache.
