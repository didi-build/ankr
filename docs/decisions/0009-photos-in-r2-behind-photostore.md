# 0009. Store photos in R2 through Foreman's BUCKET binding, behind a PhotoStore port

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0007](./0007-worker-backend-and-staging-build.md), [0013](./0013-multi-user-ready-single-allowed-email.md); Foreman's ADR 0122

## Context

Every entry holds one or more photos. D1 is a poor fit for image bytes, and the plan rules out extra paid services. Foreman sets every binding itself; its ADR 0122 adds an R2 bucket when the New project form's object storage box is ticked, with a fixed, reserved binding name. Launchpad's `wrangler.jsonc` does not declare the bucket yet.

## Decision

1. Photo files live in the private R2 bucket `ankr-staging`, bound to the Worker as `BUCKET`. D1's `photos` table stores only each photo's `r2_key` and metadata.
2. `wrangler.jsonc` declares the `BUCKET` binding (`bucket_name` `ankr-staging`) so `wrangler dev` gets a local bucket. Foreman carries the real binding over on each deploy.
3. Photo code depends on a `PhotoStore` port in `src/core/ports.ts`. `src/adapters/r2/` implements it on `BUCKET`; `src/adapters/memory/` implements it for tests and local runs.
4. Keys are `users/{user_id}/entries/{entry_id}/{photo_id}.jpg` ([ADR 0013](./0013-multi-user-ready-single-allowed-email.md)).
5. The bucket is never public. Photos are served only by `GET /api/photos/{photoId}` after the session and ownership check, with long private caching.
6. The phone resizes each photo to about 1600 px on the long side and strips EXIF before upload, which keeps uploads around 300 KB, well inside Worker request limits.
7. The `BUCKET` binding is listed in `docs/privacy/data-map.yml` (nodrift's Check 2 requires every binding there).

## Reasons

- R2 is included in the Workers plan and free of egress fees; at one person's usage it stays inside the included amounts.
- A port keeps the rules and the Worker independent of R2, so handler tests run with no cloud at all.
- Serving only through the Worker keeps the auth check on every photo.

## Consequences

- Tickets 1 to 6 don't touch photos; ticket 7 plugs `PhotoStore` in.
- A photo row can exist before its bytes do: `uploaded_at` stays empty until R2 has the file, and the app shows a placeholder until then.
- Deleting an account must delete R2 objects as well as D1 rows; the `users/{user_id}/` prefix makes that one listing.
