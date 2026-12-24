# Architecture overview — Ankr

Ankr is a personal, installable web app for routine eating. You snap a photo of a meal or snack, the app logs the date and time, and Today shows the day as a timeline of meals, the gaps between them and a countdown to the next eating window. It is routine-focused: no calories, macros or scores.

This page is the map. Each choice an agent might otherwise guess has its own decision record in [docs/decisions/](../decisions/), linked inline. The approved v1 build plan this page follows is the "Ankr v1 build plan" doc (2026-12-14).

## v1 scope

[ADR 0017](../decisions/0017-v1-scope-routine-not-nutrition.md) holds the full list and the reasons.

| Area        | In v1                                                                                                                      | Later                                                                                                                                                    |
| ----------- | -------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Log food    | Photo (camera or library), auto time, auto name from time of day, optional note, several photos per entry, join last entry | Editing more than the note ([ADR 0040](../decisions/0040-edit-and-delete-logs.md))                                                                       |
| Today       | Day timeline, gaps between meals, countdown to the next window, Going to bed                                               | Nudges (lock-screen reminders, snooze)                                                                                                                   |
| Days        | Photos (per-day timeline) and Trends (week dot chart)                                                                      |                                                                                                                                                          |
| Day rules   | Day starts at the first log, 5 AM cutoff, Going to bed, auto-close at midnight, night logs                                 | Wake-up capture                                                                                                                                          |
| Sign-in     | Google once, then a passkey (phone biometrics)                                                                             | Invite list for more people                                                                                                                              |
| Offline     | Logs saved on the phone first and sent when back online                                                                    |                                                                                                                                                          |
| Home screen | Installable app; the shortcut opens Log food, a normal open lands on Today                                                 | Android app with a home screen widget (gap since the last log, the day's rope; tap opens Log food) ([ADR 0030](../decisions/0030-home-screen-widget.md)) |
| Settings    | Time zone, 5 AM cutoff, privacy page, Export, Delete account                                                               | Rhythm targets for nudges                                                                                                                                |

Out of scope until Didi works with a dietitian again: nutrition, macros, food tagging.

## System map

```mermaid
flowchart LR
  subgraph Phone["Phone (installed web app)"]
    App["Rhythm app<br/>Today · Add · Days · Settings"]
    SW["Service worker<br/>app shell cache, sends the queue"]
    Q[("Upload queue<br/>IndexedDB")]
    Cookie["Session cookie<br/>HttpOnly, 30 days"]
    PK["Passkey<br/>private key stays on the phone"]
  end
  subgraph CF["Cloudflare (Workers paid plan)"]
    Static["Static files at /<br/>free requests"]
    W["Worker at /api/*<br/>auth, validation, day rules"]
    D1[("D1: DB<br/>ankr-staging")]
    R2[("R2: BUCKET<br/>ankr-staging, private")]
  end
  Google["Google<br/>first sign-in only"]
  GH["GitHub + CI<br/>npm run check"]
  Foreman["Foreman<br/>deploys on merge"]

  App -->|loads app| Static
  App -->|HTTPS /api| W
  SW --> Q
  W -->|SQL| D1
  W -->|read / write| R2
  W -.->|verify ID token| Google
  GH --> Foreman -->|deploys| W
```

One launchpad project: one Cloudflare Worker serves the app as static files and runs code only on `/api/*` ([ADR 0007](../decisions/0007-worker-backend-and-staging-build.md)). Google is used only on the first sign-in on a phone. Everything stays inside the existing Workers paid plan with no new paid services.

## Boundaries

- **In scope:** the installable web app, its service worker and offline queue, the Worker API, the D1 schema and migrations, photo storage in R2, sign-in, and the privacy files under `docs/privacy/`.
- **Out of scope:** Cloudflare resources and bindings (Foreman makes and binds them), the Google OAuth client (set up by Didi in the Google Cloud console), secret values (Foreman's Set project secret form), and deploys (Foreman, from CI's `staging-site` build).

## Code layers

```mermaid
flowchart LR
  app["src/app<br/>screens, router, offline queue"] -->|imports| core["src/core<br/>day rules, names, gaps,<br/>next window. Pure, no I/O"]
  worker["src/worker<br/>routes, auth, validation"] -->|imports| core
  core -->|defines| ports["src/core/ports.ts<br/>EntryRepo, PhotoStore, Clock, IdSource"]
  adapters["src/adapters<br/>d1 · r2 · memory"] -->|implement| ports
  worker -->|wires up| adapters
```

| Layer          | Path                                             | Holds                                                                                                                                                                              |
| -------------- | ------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Rules          | `src/core/`                                      | Pure TypeScript: which day a log belongs to, entry names, gaps, next window, whether a new photo joins the last entry                                                              |
| Ports          | `src/core/ports.ts`                              | Interfaces: `EntryRepo`, `PhotoStore`, `Clock`, `IdSource`                                                                                                                         |
| Adapters       | `src/adapters/`                                  | `d1/` (EntryRepo on D1), `r2/` (PhotoStore on the `BUCKET` binding), `memory/` (in-memory fakes for tests and local runs)                                                          |
| Backend        | `src/worker/`                                    | Routes, auth middleware, request validation; wires adapters to the env bindings                                                                                                    |
| App            | `src/app/`                                       | The Rhythm screens wired to data: Today, Add, Days, Settings, Sign-in, Offline; router; offline queue client                                                                       |
| Service worker | `src/app/sw.ts`                                  | Precaches the app shell, holds the upload queue, retries with Background Sync                                                                                                      |
| Install        | `public/manifest.webmanifest`, `public/icons/`   | Installed app: opens on Today, long-press Log food shortcut opens Add ([install runbook](../runbooks/install-on-phone.md))                                                         |
| Android app    | `android/`, `public/.well-known/assetlinks.json` | Trusted Web Activity shell that opens the site full screen in Chrome ([ADR 0021](../decisions/0021-android-app-as-trusted-web-activity.md), [runbook](../runbooks/android-app.md)) |
| Design         | `components/`, `screens/`, `design/BRIEF.md`     | The Rhythm prototype ported as the already-picked design; screens pixel-locked by Foreman ([ADR 0015](../decisions/0015-port-rhythm-as-picked-design.md))                          |

Principles:

- The day rules live once in `src/core` and both the phone and the Worker import them, so the two never disagree ([ADR 0011](../decisions/0011-day-rules-in-shared-core.md)).
- The Worker trusts nothing from the phone except IDs and each photo's capture time. Derived values (names, gaps, `day`) are computed by `src/core`, never typed by hand.
- Every module starts with a short header comment saying what it owns.

## Interfaces

### Inbound: the API

JSON routes under `/api`. Every route except health and sign-in needs the session cookie. The two `PUT` routes are the ones the offline queue uses ([ADR 0010](../decisions/0010-offline-first-with-phone-made-ids.md)).

| Method and path                                                  | Does                                                                                                                                                                  | Touches    |
| ---------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------- |
| `GET /api/health`                                                | Template health check, unchanged                                                                                                                                      | —          |
| `GET /api/auth/google/start`, `GET /api/auth/google/callback`    | First sign-in with Google; checks `ALLOWED_EMAIL`, creates user + session                                                                                             | Google, D1 |
| `POST /api/auth/passkey/register/options`, `.../register/verify` | Adds a passkey after Google sign-in                                                                                                                                   | D1         |
| `POST /api/auth/passkey/login/options`, `.../login/verify`       | Daily sign-in with the passkey                                                                                                                                        | D1         |
| `GET /api/auth/session`, `POST /api/auth/sign-out`               | Whether the phone is signed in and has a passkey; sign out                                                                                                            | D1         |
| `PUT /api/entries/{id}`                                          | Create an entry; the same id twice is one entry                                                                                                                       | D1         |
| `PUT /api/entries/{id}/note`                                     | Replace the note ([ADR 0040](../decisions/0040-edit-and-delete-logs.md))                                                                                              | D1         |
| `DELETE /api/entries/{id}`                                       | Delete an entry with its photos; a missing one is fine                                                                                                                | R2, D1     |
| `PUT /api/entries/{id}/photos/{photoId}`                         | Upload one resized photo (JPEG body, `?takenAt=`); idempotent. Strips metadata again, reads the size from the file, writes the row, then R2, then sets `uploaded_at`  | R2, D1     |
| `GET /api/days/{day}`                                            | One day's entries with photo links, names and gaps                                                                                                                    | D1         |
| `GET /api/days?from=&to=`                                        | Range summary for Days (Photos and Trends)                                                                                                                            | D1         |
| `POST /api/days/{day}/close`                                     | Going to bed                                                                                                                                                          | D1         |
| `GET /api/photos/{photoId}`                                      | Streams a photo from R2 after an auth check, long private caching                                                                                                     | R2         |
| `GET`, `PUT /api/settings`                                       | Time zone and cutoff                                                                                                                                                  | D1         |
| `GET`, `PUT /api/routines`                                       | Wake alarm, time commitments and shared routines ([ADR 0031](../decisions/0031-wake-alarm-and-time-commitments.md), [ADR 0033](../decisions/0033-shared-routines.md)) | D1         |
| `PUT /api/runs/{id}`, `GET /api/runs?from=&to=`                  | One alarm's morning (snoozes, checklist, arrival); a newer `updatedAt` wins, and a deleted one stays deleted                                                          | D1         |

Privacy routes for Export and Delete account are added by the privacy ticket ([ADR 0016](../decisions/0016-privacy-by-design-pipeda-on-nodrift.md)).

### Outbound

| Dependency    | Binding or secret                          | Used for                                                                                             |
| ------------- | ------------------------------------------ | ---------------------------------------------------------------------------------------------------- |
| Cloudflare D1 | `DB` (database `ankr-staging`)             | All structured data                                                                                  |
| Cloudflare R2 | `BUCKET` (bucket `ankr-staging`)           | Photo files ([ADR 0009](../decisions/0009-photos-in-r2-behind-photostore.md))                        |
| Google OAuth  | `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | First sign-in on a phone ([ADR 0012](../decisions/0012-google-once-then-passkeys.md))                |
| Sessions      | `SESSION_SECRET`                           | Signing sign-in step state ([ADR 0018](../decisions/0018-simplewebauthn-and-signed-flow-cookies.md)) |
| Allow list    | `ALLOWED_EMAIL`                            | The one Google account allowed in v1                                                                 |

Both binding names are fixed by Foreman (its ADR 0122). The four secret names are listed in `src/worker/required-secrets.json`; values are set through Foreman's Set project secret form. Sign-in answers 503 until all four are set.

## Environments

| Environment | Purpose            | Notes                                                                                                                                                                                                     |
| ----------- | ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| local       | Developer machines | `npx wrangler dev` with a local D1 database and a local R2 bucket (`.dev.vars` for local secrets)                                                                                                         |
| CI          | Pull request check | CI's `preview-check` job builds and runs the site and the Worker on CI's own machine; no hosted preview                                                                                                   |
| staging     | The real app       | `ankr-staging` Worker at `https://ankr.didi.build`, deployed by Foreman from CI's build, with `DB` and `BUCKET`. This is the permanent address ([ADR 0008](../decisions/0008-staging-is-the-real-app.md)) |
| production  | None               | Not planned. A separate production would be its own decision record                                                                                                                                       |

## Data flow

### Logging a meal

Saving never waits for the network ([ADR 0010](../decisions/0010-offline-first-with-phone-made-ids.md)).

```mermaid
sequenceDiagram
  actor You
  participant App as Phone app
  participant Q as Queue (IndexedDB)
  participant SW as Service worker
  participant W as Worker
  participant D1
  participant R2
  You->>App: snap photo
  App->>App: resize to ~1600 px, strip EXIF, make UUIDs
  App->>Q: save entry + photo
  App->>App: Today shows it now
  Q->>SW: next waiting item
  SW->>W: PUT /api/entries/{id}
  W->>W: pick the day (src/core, 5 AM rule)
  W->>D1: insert, skip if it exists
  W-->>SW: 200
  SW->>W: PUT /api/entries/{id}/photos/{photoId}
  W->>R2: store users/{user}/entries/{entry}/{photo}.jpg
  W->>D1: set uploaded_at
  W-->>SW: 200
  SW->>Q: remove from queue
  Note over SW,W: No signal: wait, retry with Background Sync. A repeat is ignored, never doubled.
```

### Viewing a day

```mermaid
sequenceDiagram
  participant App as Phone app
  participant W as Worker
  participant D1
  participant R2
  App->>W: GET /api/days/2026-12-14
  W->>D1: entries + photos for that day (this user only)
  W->>W: names + gaps (src/core)
  W-->>App: JSON for the timeline
  App->>W: GET /api/photos/{id}
  W->>R2: read file
  W-->>App: image, cached privately
```

### Sign-in

```mermaid
sequenceDiagram
  actor You
  participant App as Phone app
  participant W as Worker
  participant G as Google
  participant D1
  Note over You,D1: First time on a phone
  App->>W: GET /api/auth/google/start
  W-->>App: redirect with PKCE state
  App->>G: sign in with Google
  G-->>W: callback with one-time code
  W->>G: swap code for ID token
  W->>W: email == ALLOWED_EMAIL?
  W->>D1: save user, store session hash
  W-->>App: Set-Cookie (HttpOnly, Secure, SameSite=Lax, 30 days)
  App->>W: passkey/register/options
  You->>App: fingerprint
  App->>W: public key + signed challenge
  W->>D1: save public key only
  Note over You,D1: After the cookie expires (30 days unused)
  App->>W: passkey/login/options
  You->>App: fingerprint
  App->>W: signed challenge
  W->>D1: check signature, new session
  W-->>App: Set-Cookie, then the day loads
```

## What is stored where

| Where           | What                                                                                                         |
| --------------- | ------------------------------------------------------------------------------------------------------------ |
| Phone           | Passkey private key (secure hardware), session cookie (HttpOnly), upload queue, cached days, app shell       |
| D1              | Entries, photo records, closed days, settings, users, passkey public keys, session hashes                    |
| R2              | Photo files, private, reachable only through the Worker                                                      |
| Foreman secrets | Google client secret, session secret, allowed email                                                          |
| Never stored    | Passwords (there are none), Google access tokens (used once, then dropped), fingerprints, calories or scores |

## Data model

Seven D1 tables. Photos live in R2; D1 holds only their keys. Every table and column goes into [docs/privacy/data-map.yml](../privacy/data-map.yml) in the same pull request as the migration that creates it.

| Table      | Key columns                                                                                                           | Notes                                                              |
| ---------- | --------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| `entries`  | `id` (UUID from the phone), `user_id`, `started_at` (UTC ms of first photo), `tz` (IANA), `day`, `note`, `created_at` | `day` computed by `src/core` at write. Index on (`user_id`, `day`) |
| `photos`   | `id` (UUID from the phone), `entry_id`, `taken_at`, `position`, `r2_key`, `width`, `height`, `bytes`, `uploaded_at`   | `uploaded_at` stays empty until R2 has the bytes                   |
| `days`     | `user_id`, `day`, `closed_at`, `closed_by` (`bed` or `auto`)                                                          | A row exists only for a closed day                                 |
| `settings` | `user_id`, `tz`, `day_cutoff_minutes` (default 300 = 5 AM)                                                            |                                                                    |
| `users`    | `id`, `google_sub` (unique), `email`, `created_at`                                                                    | One row in practice                                                |
| `passkeys` | `credential_id`, `user_id`, `public_key`, `sign_count`, `transports`, `created_at`, `last_used_at`                    |                                                                    |
| `sessions` | `id_hash`, `user_id`, `expires_at`, `created_at`                                                                      | Only a hash of the cookie value                                    |

Rules:

- **IDs come from the phone**, so a retried upload is recognised and ignored ([ADR 0010](../decisions/0010-offline-first-with-phone-made-ids.md)).
- **Names and gaps are derived, not stored**, so tuning the naming windows later changes nothing in the data.
- **Multi-user ready:** R2 keys are `users/{user_id}/entries/{entry_id}/{photo_id}.jpg`, and every repository method takes the user ID. Sign-in stays one allowed email in v1 ([ADR 0013](../decisions/0013-multi-user-ready-single-allowed-email.md)).
- **Changes replace:** a new note takes the old one's place and a deleted entry's rows and files go, with no history ([ADR 0040](../decisions/0040-edit-and-delete-logs.md)). A deleted run keeps only its id, day, kind and a mark.

## Day rules

Full rules in [ADR 0011](../decisions/0011-day-rules-in-shared-core.md). In short:

- A day starts at the first log and ends at Going to bed (offered after 9 PM), or closes itself at midnight if not tapped (checked on the next open; no scheduled job in v1).
- A log before 5 AM counts for the previous day. The cutoff is adjustable in Settings.
- A log after Going to bed and before 5 AM still counts for that day and shows below the bedtime marker as "during the night". The day does not reopen and no countdown starts.
- The next window opens 3 to 4 hours after an entry's first photo. A photo within an hour of the last entry is offered as part of it.
- Names come from the first photo's time: Breakfast is the first log before 11:30; Lunch 11:30 to 2:30; Dinner 5:30 to 9:30; anything else is a Morning, Afternoon, Evening or Late snack. These windows are a first guess, easy to tune.

## Offline and caching

- The app is offline-first: the IndexedDB queue holds new entries and resized photos until the server confirms each one ([ADR 0010](../decisions/0010-offline-first-with-phone-made-ids.md)).
- The service worker precaches the app shell. Hashed build files are cached for a year (immutable) at Cloudflare and on the phone; `index.html` is always revalidated so a new version shows on the next open ([ADR 0014](../decisions/0014-cache-app-shell-and-hashed-assets.md)).
- Reads cache the last fetched days, so Today and Days open offline with what was last seen.

## Privacy

Ankr holds health-adjacent personal data, so it is designed for PIPEDA from day one, on top of nodrift ([ADR 0016](../decisions/0016-privacy-by-design-pipeda-on-nodrift.md)): the data map and subprocessors list stay current, photos lose EXIF (including location) on the phone, Settings gets a privacy page, Export and Delete account, and a retention purge removes expired sessions and deleted data. Personal data stays out of Worker logs.

## Testing seams

| Seam                                                              | Type                      | What it proves                                                                                                                     |
| ----------------------------------------------------------------- | ------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `src/core` rules                                                  | Unit                      | 5 AM rule across midnight and time-zone changes, naming windows at their edges, gaps, next window, join within an hour, night logs |
| Worker handlers + memory adapters, including cross-user isolation | Unit                      | Each route's status, validation, auth required, idempotent `PUT`s; one user can't read another's entry or photo                    |
| D1 adapter against local D1 (`wrangler dev`)                      | Integration               | Migrations apply, queries match the repository interface                                                                           |
| R2 adapter against the local R2 binding                           | Integration               | Write, read, missing photo                                                                                                         |
| Offline queue with a fake transport                               | Unit                      | Order, retry, nothing lost, nothing duplicated                                                                                     |
| Screens                                                           | Foreman's screenshot lock | Ported Rhythm screens still render pixel for pixel                                                                                 |
| Login and a full log on a real phone                              | Manual check on staging   | Passkey, camera, install, shortcut                                                                                                 |

Every test file starts with a comment naming its seam, and `npm run check` gates every pull request.

## Build order

Eleven tickets, each one small pull request. This docs pass is ticket 1.

1. Repo and architecture docs (this page and ADRs 0008 to 0017).
2. Port the Rhythm design (`design/BRIEF.md`, components and screens).
3. Day rules in `src/core`.
4. Data layer: first migration, data map entries, `EntryRepo` with D1 and memory adapters.
5. Entry and day API without photos, behind a temporary dev-only auth guard.
6. Sign-in: Google, then passkey; sessions; remove the dev guard (done, [ADR 0018](../decisions/0018-simplewebauthn-and-signed-flow-cookies.md)).
7. Photos: `PhotoStore` on `BUCKET`, upload and serve routes, resize on the phone (`src/app/photo-prep.ts`), metadata strip shared in `src/core/jpeg.ts`, and a temporary `/photo-check/` page for the staging check (deleted in ticket 8).
8. Wire the screens to data: one React app at `/` (`src/app/App.tsx`, pages in `src/app/pages`, view models in `src/app/view`) replaces the temporary `/signin/` and `/photo-check/` pages.
9. Offline queue and installable app (service worker, manifest with the Log food shortcut, caching). The install part ships first, on its own: manifest, icons and the Log food shortcut ([install runbook](../runbooks/install-on-phone.md)).
10. Privacy (PIPEDA), built on nodrift.
11. Hardening: auto-close at midnight, empty and error states, accessibility, README.

## Open questions

- **Home-screen widget:** the Flutter Android app has a real widget (ADR 0030) in three sizes (1×1, 2×1, 2×2), drawn on the phone from a day plan the app hands over, plus the long-press Log food shortcut on its icon.
- **Single-option design item (before ticket 2):** confirm Foreman accepts a design item that ports an already-picked design with no second option ([ADR 0015](../decisions/0015-port-rhythm-as-picked-design.md)).
- **Naming windows:** a first guess; tune once real days are logged.

Resolved: the domain is `ankr.didi.build` ([ADR 0008](../decisions/0008-staging-is-the-real-app.md)); the R2 binding is `BUCKET` ([ADR 0009](../decisions/0009-photos-in-r2-behind-photostore.md)); the WebAuthn library is SimpleWebAuthn ([ADR 0018](../decisions/0018-simplewebauthn-and-signed-flow-cookies.md)).
