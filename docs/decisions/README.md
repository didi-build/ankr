# Decision records

Lightweight ADRs: one file per decision, numbered in order.

## Format

Use [0000-template.md](./0000-template.md). Filename pattern: `NNNN-short-title.md`.

## When to write one

- Choosing a library, protocol, or deployment model
- Anything an agent might otherwise guess

## Index

| ADR                                                                                        | Decision                                                                                         |
| ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------ |
| [0001](./0001-template-bootstrap.md) to [0007](./0007-worker-backend-and-staging-build.md) | Launchpad template decisions, inherited                                                          |
| [0008](./0008-staging-is-the-real-app.md)                                                  | Use the staging Worker at ankr.didi.build as the real app                                        |
| [0009](./0009-photos-in-r2-behind-photostore.md)                                           | Store photos in R2 through the `BUCKET` binding, behind `PhotoStore`                             |
| [0010](./0010-offline-first-with-phone-made-ids.md)                                        | Save logs on the phone first; phone-made IDs and idempotent PUTs                                 |
| [0011](./0011-day-rules-in-shared-core.md)                                                 | Keep the day rules in one pure module shared by phone and Worker                                 |
| [0012](./0012-google-once-then-passkeys.md)                                                | Sign in with Google once, then a passkey, on hashed session cookies                              |
| [0013](./0013-multi-user-ready-single-allowed-email.md)                                    | Data model ready for more users, one allowed email in v1                                         |
| [0014](./0014-cache-app-shell-and-hashed-assets.md)                                        | Precache the app shell; cache hashed build files for a year                                      |
| [0015](./0015-port-rhythm-as-picked-design.md)                                             | Port the Rhythm prototype as the already-picked design                                           |
| [0016](./0016-privacy-by-design-pipeda-on-nodrift.md)                                      | Design for PIPEDA from day one, built on nodrift                                                 |
| [0017](./0017-v1-scope-routine-not-nutrition.md)                                           | Scope v1 to logging and routine, not nutrition                                                   |
| [0018](./0018-simplewebauthn-and-signed-flow-cookies.md)                                   | Check passkeys with SimpleWebAuthn; sign-in steps in signed cookies                              |
| [0019](./0019-sea-glass-accent-and-anchor-mark.md)                                         | Use Sea glass as the one accent and a ship's anchor as the mark                                  |
| [0020](./0020-export-delete-and-session-purge.md)                                          | Export as a streamed zip, delete in place, purge sessions at sign-in                             |
| [0021](./0021-android-app-as-trusted-web-activity.md)                                      | Wrap the web app in a Trusted Web Activity for Android                                           |
| [0023](./0023-keep-pages-mounted-and-cache-reads.md)                                       | Keep Today and Days mounted, share one read cache, draw placeholders first                       |
| [0024](./0024-splash-tide-follows-loading.md)                                              | A splash drawn by the page, whose tide is the loading progress                                   |
| [0025](./0025-nudge-list-from-the-server.md)                                               | The Android app fetches its nudge list from the server                                           |
| [0026](./0026-nudges-ring-like-alarms.md)                                                  | Nudges ring like alarms, with the anchor-drop screen                                             |
| [0027](./0027-nudge-settings-and-account-sheet.md)                                         | Nudge settings live on the server; My rhythm and the Account sheet                               |
| [0028](./0028-android-alerts-banner-pinned-and-channels.md)                                | The app rings by My rhythm: large banner, anchor screen, pinned notification                     |
| [0029](./0029-port-the-android-app-to-flutter.md)                                          | Port the Android app to Flutter, Android first (proposed)                                        |
| [0030](./0030-home-screen-widget.md)                                                       | One home screen widget, drawn on the phone from a day plan (proposed)                            |
| [0031](./0031-wake-alarm-and-time-commitments.md)                                          | A wake alarm and time commitment alarms (proposed)                                               |
| [0032](./0032-my-rhythm-day-timeline.md)                                                   | My rhythm as a day timeline: a wake time per day, each stop's own alert (proposed)               |
| [0033](./0033-shared-routines.md)                                                          | Routines set up once and shared by several commitments (proposed)                                |
| [0034](./0034-in-app-updates-from-github-releases.md)                                      | The Android app updates itself from the GitHub releases, except in a store build (proposed)      |
| [0035](./0035-small-items-ticked-live.md)                                                  | A task's small items are ticked live, and the task waits for them (proposed)                     |
| [0036](./0036-starter-routine.md)                                                          | "Getting ready" comes ready-made, and the starter gym uses it (proposed)                         |
| [0037](./0037-reorder-live.md)                                                             | The order can change on the live checklist, for that time only (proposed)                        |
| [0038](./0038-not-today-and-lists-that-end.md)                                             | "Not today" tucked away, lists that end, and days that show only what happened (proposed)        |
| [0039](./0039-missed-commitment-keeps-its-routine.md)                                      | A missed commitment leaves the day, and what was done of its routine stays (proposed)            |
| [0040](./0040-edit-and-delete-logs.md)                                                     | Notes can be changed, and logs, gyms and wake-ups deleted with an Undo (proposed)                |
| [0041](./0041-my-rhythm-deletes-the-same-way.md)                                           | My rhythm deletes the way Today does (proposed)                                                  |
| [0042](./0042-any-time.md)                                                                 | A commitment or a routine can be started, planned or logged at any time (proposed)               |
| [0043](./0043-just-once.md)                                                                | Something can be set just once, and its list counts down to leaving (proposed)                   |
| [0044](./0044-get-ready-now.md)                                                            | A routine can be started right away against a time (proposed)                                    |
| [0045](./0045-list-as-a-header.md)                                                         | A running list is a header over the app, and food is always one tap away (proposed)              |
| [0046](./0046-lists-end-on-heading-out.md)                                                 | A list ends on heading out, its time can move, and falling behind gets one small buzz (proposed) |
| [0047](./0047-choose-when-to-eat.md)                                                       | A plan asks when you will eat, and eating is a step on the list (proposed)                       |
| [0048](./0048-add-a-step-live.md)                                                          | A step can be added while a list runs, for that time only (proposed)                             |
| [0049](./0049-skip-the-next-one.md)                                                        | The next wake alarm or commitment can be skipped, and the week after it is back (proposed)       |
| [0050](./0050-move-the-next-one.md)                                                        | The next wake alarm or commitment can be at another time, just once (proposed)                   |
| [0051](./0051-just-once-opens-on-today.md)                                                 | "Be somewhere on time" opens on today, and rings again when it is moved (proposed)               |
| [0052](./0052-not-starting-yet.md)                                                         | "Not starting yet" opens the list without timing its first step (superseded by 0054)             |
| [0053](./0053-first-nudge-after-waking.md)                                                 | The first food nudge waits until 30 minutes after a late wake-up (proposed)                      |
| [0054](./0054-mental-preparation.md)                                                       | Every list opens with "Mental preparation", a timed step (proposed)                              |
| [0055](./0055-alarm-screen-comes-back.md)                                                  | A ringing alarm's screen comes back after another app's alarm (proposed)                         |
