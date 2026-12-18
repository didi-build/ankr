# 0029. Port the Android app to Flutter, Android first

- **Status:** accepted
- **Date:** 2026-12-18
- **Related:** [0010](./0010-offline-first-with-phone-made-ids.md), [0011](./0011-day-rules-in-shared-core.md), [0012](./0012-google-once-then-passkeys.md), [0021](./0021-android-app-as-trusted-web-activity.md), [0025](./0025-nudge-list-from-the-server.md), [0028](./0028-android-alerts-banner-pinned-and-channels.md)

## Context

The Android app is a Trusted Web Activity ([ADR 0021](./0021-android-app-as-trusted-web-activity.md)): the React app runs in Chrome, and Java code adds alarms, the anchor screen, the banner and the Developer log. On Didi's phone the app does not feel snappy and flashes now and then. The page and the Java code share no memory, so they talk through `intent://` links and full page reloads, and the alarms learn about logs only from the server ([ADR 0025](./0025-nudge-list-from-the-server.md)). Logging with no signal is not built yet.

The sizing spike (2026-12-18) compared fixing the web app, a Kotlin app beside the React web app, and Flutter. Didi chose Flutter (2026-12-18): one codebase that can later also build iPhone and web, shipped for Android only for now.

## Decision

1. **A Flutter app in `app/`** replaces the TWA in `android/`. It keeps the package `build.didi.ankr` and the release signing key, so the release installs over the current app. Test builds use `build.didi.ankr.next` until switch-over, so they install beside it.
2. **Android only.** iPhone and Flutter web are not built now. They are switched on when someone needs them (an iPhone app needs a paid Apple developer account).
3. **The Worker stays** with its routes, D1 and R2. It adds: the session token in an `Authorization: Bearer` header next to the cookie (same `sessions` table and 30-day rule); a Google ID-token sign-in route (same allowed-email check); passkey ceremonies from the app (the app's `android:apk-key-hash` origin and `delegate_permission/common.get_login_creds` in `assetlinks.json`).
4. **Sign-in on the phone** goes through Android Credential Manager (Google account and passkeys) by a small Kotlin bridge in the app, not a community package. The token is kept in Android Keystore-backed storage.
5. **Offline first on the phone.** A local SQLite database holds logs, photos waiting to send and the last answers from the server. Save writes there first, and an outbox sends the same idempotent `PUT`s ([ADR 0010](./0010-offline-first-with-phone-made-ids.md)) in the background.
6. **Day, gap and nudge rules** are ported to Dart. One set of JSON test cases runs against both `src/core` (Vitest) and the Dart port (`flutter test`), so the two can't drift. The server stays the source of truth for the stored day ([ADR 0011](./0011-day-rules-in-shared-core.md)).
7. **The Java alarm code is kept** and moved into the Flutter app's Android module. Alarms are scheduled from the local database through a platform channel, so a log moves the next alarm at once, with or without signal. The server nudge fetch and the page links go.
8. **A port, not a redesign.** Screens match the current Rhythm design and motion; costly effects (full-page blur while pages move) are kept only where they stay smooth.
9. **The React web app stays live and frozen** (landing page, privacy page, anyone on the web) until the Flutter app matches it; retiring it is a later decision.
10. **Build and checks.** CI runs `flutter analyze`, `flutter test` and golden screenshot tests, and builds the signed APK in GitHub Actions as today. Golden tests replace the React gallery's screenshot checks for app screens; the two-option design rule applies to Flutter widgets.

## Reasons

- The lag and flashes come partly from the web stack and partly from the page and the Android code living apart. One native app removes both the page reloads and the link round trips.
- Flutter draws with its own engine on Android and feels native, and its code can later target iPhone and web, which a Kotlin app can't.
- Keeping the Worker and the Java alarms keeps the riskiest, already-tested parts unchanged.
- Credential Manager is Google's supported path for both Google sign-in and passkeys in apps; a thin bridge avoids depending on community-maintained packages for sign-in.

## Consequences

- Two languages hold the day rules (TypeScript on the server, Dart on the phone); the shared test cases keep them equal.
- Every screen is rebuilt: about 28 pull requests in six phases (the "Ankr Flutter port plan" page).
- Didi adds Android OAuth clients for both package names in Google Cloud (a manual step).
- After switch-over, one passkey sign-in is needed, since the app no longer shares Chrome's cookie.
- Until the React app is retired, a feature added to the Flutter app is not on the web.
- ADR 0021 (TWA) and ADR 0025 (nudge list from the server) are superseded at switch-over.
