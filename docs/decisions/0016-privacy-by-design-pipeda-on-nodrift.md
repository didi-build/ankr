# 0016. Design for PIPEDA from day one, built on nodrift

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0003](./0003-nodrift-in-launchpad.md), [0009](./0009-photos-in-r2-behind-photostore.md), [0013](./0013-multi-user-ready-single-allowed-email.md)

## Context

Even with one user, Ankr holds health-adjacent personal data: meal photos, times and notes. Didi wants it PIPEDA compliant. Foreman starts the repository with nodrift, which already checks the data map against D1 migrations, requires every Wrangler binding on an `other_items` entry, and scaffolds `subprocessors.yml`, the breach-response runbook and record template (PIPEDA s.10.1), the account-deletion runbook, `SECURITY.md` and a PR privacy checklist. nodrift does not check for personal data in logs.

## Decision

1. **Now (ticket 1):** the data map lists both bindings, `DB` and `BUCKET`, and `subprocessors.yml` lists Cloudflare and Google.
2. **With each migration:** every new table and column is declared in `docs/privacy/data-map.yml` in the same pull request (`npm run nodrift` enforces it).
3. **Ticket 10, Privacy:**
   - Fill the breach-response and account-deletion runbooks for Ankr's stores.
   - A privacy page in Settings, built from the data map: what is collected, why, and that Cloudflare may process it outside Canada.
   - Export my data: entries plus photos as a zip.
   - Delete account: every D1 row and every R2 object under `users/{user_id}/`, automating the deletion runbook.
   - Strip EXIF, including location, on the phone before upload (done with the resize).
   - A retention purge for expired sessions and deleted data, noting that D1 Time Travel keeps deleted rows for up to 30 days.
4. **Always:** personal data stays out of Worker logs, by rule and review, since nodrift doesn't check logs.

## Reasons

- Privacy is cheap to design in and expensive to retrofit.
- nodrift turns the data map into a CI check, so it can't silently go stale.
- Per-user keys and queries ([ADR 0013](./0013-multi-user-ready-single-allowed-email.md)) make export and deletion straightforward.

## Consequences

- Privacy is ticket 10 of 11, before hardening.
- A table or binding added without a data-map entry fails `npm run check`.
- The privacy files are starting points, not legal advice.
