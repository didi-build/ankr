# 0020. Export as a streamed zip, delete in place, purge sessions at sign-in

- **Status:** accepted
- **Date:** 2026-12-15
- **Related:** [0016](./0016-privacy-by-design-pipeda-on-nodrift.md) (ticket 10's list), [0013](./0013-multi-user-ready-single-allowed-email.md), [0009](./0009-photos-in-r2-behind-photostore.md)

## Context

ADR 0016 asks ticket 10 for Export (entries plus photos as a zip), Delete account (every D1 row and every R2 object under `users/{user_id}/`) and a retention purge of expired sessions and deleted data. A Worker has about 128 MB of memory, and a year of photos can be larger than that.

## Decision

1. **Export:** `GET /api/account/export` answers a zip that is streamed as it is built, so no photo is held whole and the archive is never in memory. The zip uses no compression (JPEGs don't shrink), and each file's size and checksum follow its bytes (zip "data descriptors"). It holds `data.json` (account, settings, entries with their photos' details, closed days, passkey dates), `README.txt`, and `photos/{day}/{entry id}-{position}.jpg`. The zip writer is pure code in `src/core/zip.ts`.
2. **Delete account:** `DELETE /api/account` removes, in this order:
   1. every R2 object under `users/{user_id}/`, by listing the prefix, so files with no row go too;
   2. the user's entries, photos, closed days and settings (`EntryRepo.deleteAll`);
   3. their passkeys, sessions and user row (`AuthStore.deleteUser`).

   A failure part way leaves the user able to sign in and try again, since sign-in data goes last. The answer clears the session cookie. The phone then forgets its passkey flag and its cached pages.

3. **Purge:** expired sessions are deleted whenever someone signs in (`AuthStore.purgeExpiredSessions`), not on a schedule. Ankr has one user who signs in every few weeks at most, so a scheduled job would add a moving part for no gain. Deleted data needs no purge of its own, because Delete account removes rows outright. D1 Time Travel keeps a copy of deleted rows for up to 30 days, and R2 keeps none. The privacy section says "backups age out within 30 days".

## Reasons

- Streaming keeps Export inside a Worker's memory however large the log grows.
- Deleting R2 first means a failed delete never leaves orphan photos behind rows that are already gone.
- A purge at sign-in needs no cron trigger, which Foreman's deploy has not been checked to support.

## Consequences

- A zip over 4 GB would need zip64. It is far beyond one person's meal photos, so it is not handled.
- If nobody signs in for months, expired session rows wait until the next sign-in. They hold only a hash and dates.
- The passkey stays in the phone's password manager after a delete. The app tells the person they can remove it there.
