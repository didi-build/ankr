# 0010. Save logs on the phone first and sync with phone-made IDs and idempotent PUTs

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0011](./0011-day-rules-in-shared-core.md), [0014](./0014-cache-app-shell-and-hashed-assets.md)

## Context

Meals are logged wherever Didi is, often with weak or no signal. A log must never be lost to a bad connection, and a retry must never create a second meal.

## Decision

1. **Phone first.** Saving an entry writes it and its resized photos to an IndexedDB queue on the phone, and Today shows it at once.
2. **Phone-made IDs.** The phone makes a UUID for each entry and each photo before anything is sent. Every send carries the same ID.
3. **Idempotent PUTs.** The queue uses `PUT /api/entries/{id}` and `PUT /api/entries/{id}/photos/{photoId}`. If the row already exists, the Worker treats the request as done and returns success; it never creates a duplicate.
4. **Order and retry.** The service worker sends queued items in order, the entry first, then each photo. On failure it retries with Background Sync when the phone is back online, and with backoff while the app is open.
5. **Confirm before removing.** An item leaves the queue only after the server confirms it. Entries still waiting show a small "waiting to send" state (the Offline screen in the design).
6. **The day is decided on the server.** A queued entry carries its UTC start time and IANA time zone. The phone can show a provisional day using the same `src/core` rules; the Worker computes the stored `day` when the entry arrives ([ADR 0011](./0011-day-rules-in-shared-core.md)).
7. **Reads offline.** The last fetched days are cached, so Today and Days open offline with what was last seen.
8. The queue logic is a plain module behind a transport interface, so it is unit-tested with a fake transport and no browser.

## Reasons

- An ID made on the phone is the only way a retry after a lost response can be recognised as the same log.
- `PUT` to a known URL states the result, not an action, so sending it twice is harmless.
- Keeping the queue logic out of the service worker file makes order, retry and duplicate handling testable.

## Consequences

- The Worker must validate client IDs (UUID format, owned by the caller) and never trust any other client-computed value.
- Photos can arrive after their entry; the API and screens handle an entry whose photos are not uploaded yet.
- Editing an entry later needs its own design, since `PUT` here means create-once ([0040](./0040-edit-and-delete-logs.md)).
