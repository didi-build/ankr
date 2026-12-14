# 0013. Build the data model ready for more users, with one allowed email in v1

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0009](./0009-photos-in-r2-behind-photostore.md), [0012](./0012-google-once-then-passkeys.md)

## Context

Ankr is for Didi alone today, but Didi may let other people use it later. Retrofitting user separation into storage keys and queries is costly; doing it now is cheap.

## Decision

1. Every table that holds user data carries `user_id`, and every ID is a UUID.
2. R2 keys start with the user: `users/{user_id}/entries/{entry_id}/{photo_id}.jpg`.
3. Every repository method (`EntryRepo`, `PhotoStore`) takes the user ID as a required argument, so no query can leave it out.
4. A test proves one user cannot read another's entry or photo (Worker handlers on memory adapters).
5. Sign-in stays limited to one email, the `ALLOWED_EMAIL` secret, in v1. An invite list is later work.

## Reasons

- Separating users at the key and query level makes per-user export and deletion one prefix or one `WHERE user_id = ?`.
- Making `userId` a required parameter turns a forgotten filter into a type error.

## Consequences

- Opening Ankr to more people later is a sign-in change (an invite list), not a data migration.
- Account deletion and export work per user from the start ([ADR 0016](./0016-privacy-by-design-pipeda-on-nodrift.md)).
- There is still one environment; more users would share `ankr.didi.build`.
