# 0025. The Android app fetches its nudge list from the server

- **Status:** proposed
- **Date:** 2026-12-17
- **Related:** supersedes the hand-over in [0022](./0022-nudges-ring-on-the-phone.md) (decision 2); [0012](./0012-google-once-then-passkeys.md) (sessions); [0021](./0021-android-app-as-trusted-web-activity.md) (the Android app)

## Context

ADR 0022 had the page hand the nudge list to the Android app over the TWA postMessage channel. On Didi's phone (versions 4 to 12 of the app, 2026-12-16/17), Chrome reported every step as working: the origin check passed, the channel opened, and the hello was sent. Yet the page never got a message. Others report the same: [android-browser-helper #514](https://github.com/GoogleChrome/android-browser-helper/issues/514), and [#602](https://github.com/GoogleChrome/android-browser-helper/issues/602) / [Chromium 533785362](https://issues.chromium.org/issues/533785362), a Chrome 150 regression. Version 12 copied Google's sample step for step and still failed. Didi chose to fetch the list from the server (2026-12-17).

## Decision

1. **The server builds the list.** `GET /api/nudges?tz=` (`src/worker/nudges.ts`) answers `{ type: "ankr.nudges", version: 1, nudges, tomorrowMorning }`, built by `nudgeMessage` in `src/core/nudges.ts`, the same rules as before.
   - It lists the **whole day**, past nudges included. So the list changes only when a log, Going to bed or a new day changes the plan, and a fetch never clears a nudge that is showing. The app arms only the nudges still to come.
   - The time zone is the one saved in Settings; the phone's own (`?tz=`) is used only when none is saved.
2. **The app has its own key, which reads nothing but this list.**
   - The app makes 32 random bytes once and keeps them (`NudgeStore`). Until a fetch with the key works, every launch opens `/api/nudges/connect?key=<key>&next=<page>` full screen. Chrome sends the session cookie; when someone is signed in, the Worker lets the key read their nudges, then redirects to the page (always within the site).
   - Anyone who gets the signed-in person to open a connect link carrying their own key could read that person's nudge list (meal-gap times, nothing else) until the key ends or Delete account removes it. Accepted for a one-person app. A `Sec-Fetch-Site: none` check was tried in v14; Didi's phone didn't send it for the app's launch, so no key registered. The key appears in the request's address, so it may show in Cloudflare's request logs.
   - Why not through the page: v13 handed the key to the page in the address (`#nudgeKey=`), to register only when the referrer was `android-app://build.didi.ankr`. On Didi's phone (2026-12-17) no key ever registered, and v14 replaced it with this server step.
   - The key is stored like a session: D1 keeps only SHA-256 of `"nudge-key:" + key`, so a key is never a session cookie and a session cookie is never a key. It lasts 30 days from its last use. Delete account removes it with the user's sessions.
3. **The app fetches when Ankr opens, every 15 minutes while the phone is awake, and right before a nudge rings** (`NudgeFetch`). The check before ringing waits at most 5 seconds. If the fresh list no longer has the nudge (Didi logged since), it doesn't ring. With no signal, it rings as planned.
4. The postMessage channel is removed (`src/app/nudge-channel.ts`, the app's `PostMessageService`). `assetlinks.json` keeps `use_as_origin`, which is harmless.

## Consequences

- Alarms already armed ring with no signal, as before. The list can only be stale when Didi logs with no signal, which can't happen until the offline queue exists. A log made on any device reaches the phone's alarms within 15 minutes, and always before a nudge rings when there is signal.
- The app needs the `INTERNET` permission and one sign-in in the app (the first launch while signed in connects it).
- A fully native app could save a log and re-plan its alarms with no signal at all. That is a separate decision.
