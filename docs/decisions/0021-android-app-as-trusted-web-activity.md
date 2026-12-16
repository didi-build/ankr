# 0021. Wrap the web app in a Trusted Web Activity for Android

- **Status:** accepted
- **Date:** 2026-12-15

## Context

Ankr is an installable web app ([ADR 0007](0007-worker-backend-and-staging-build.md)). Didi wants three things a web app cannot do on Android: a home-screen **Log food** widget, nudges that ring as a full-screen alarm (swipe opens Log food, snooze is In 30 min), and Ankr's own Calendar-style notification channels. Android home-screen widgets and full-screen alarms need an installed Android app. The research spike compared a Trusted Web Activity shell with WebView wrappers such as Capacitor (the "Android shell options" page, 2026-12-15).

## Decision

- Ship a thin Android app made with **Bubblewrap** (`@bubblewrap/core` 1.28.1): a Trusted Web Activity (TWA) that opens `https://ankr.didi.build/` in Chrome with no address bar. The web app stays the real app; the Android project lives in `android/`.
- **Package name `build.didi.ankr`** (the domain reversed). It is the app's permanent id: changing it makes a different app.
- **Digital Asset Links.** `public/.well-known/assetlinks.json` names the package and the SHA-256 fingerprint of the release signing key; `android/twa-manifest.json` lists the same fingerprint and the app's manifest names the site. `test/android-asset-links.test.ts` keeps the two in step. The file is a static asset, so the Worker and its `/api` routes are untouched.
- **Signing.** One release key (PKCS12, alias `ankr`, RSA 3072, valid to 2059). CI reads it from the GitHub Actions secrets `ANKR_KEYSTORE_BASE64` and `ANKR_KEYSTORE_PASSWORD`; a backup is kept outside the repo by Didi. The key is never committed (`android/.gitignore`).
- **Build.** `.github/workflows/android.yml` builds a signed release APK on the runner's JDK 17 and Android SDK when `android/` or the trust file changes, checks that its key matches `assetlinks.json`, and uploads `ankr.apk` as a CI artifact. On main it publishes the APK as the latest GitHub release, so `https://github.com/didi-build/ankr/releases/latest/download/ankr.apk` is always the newest build. This repo's own CI and the site build do not need Java.
- **Install** is a sideloaded APK offered from the site, not the Play Store. Play would strip the full-screen intent permission from an app that is not an alarm clock.
- **Web side.** Settings shows one Android row (get, open or update the app), and the app tells the page its version with `?android=<versionCode>` on launch (`src/app/android-app.ts`, runbook).
- Native pieces come in later pull requests, each small: the Log food widget, notification channels, and a test of turning delegated web push into a full-screen alarm (Firebase Cloud Messaging only if that test fails).

## Reasons

- A TWA runs the site in Chrome itself, so the session cookie, passkeys ([ADR 0012](0012-google-once-then-passkeys.md)), the service worker, the offline queue and web push carry over with no sign-in. Google blocks its OAuth sign-in inside embedded WebViews, which rules out WebView wrappers for Ankr's first sign-in.
- Bubblewrap is Google's maintained generator for TWAs; PWABuilder uses it underneath.
- Keeping the key in GitHub secrets lets every merge build an installable APK with no one's computer involved.

## Consequences

- Losing the signing key means the next version can't update the installed one: it needs an uninstall and reinstall (data lives on the server and in Chrome, so nothing is lost). Keep the backup.
- Rotating the key means adding the new fingerprint to `assetlinks.json` before shipping an APK signed with it.
- The Android app needs Chrome (or another browser that supports TWAs); without one it falls back to a Custom Tab with an address bar.
- Android's developer verification will require the package name to be registered to a verified developer (global in 2027). Didi has a Play Console account; registration is Didi's step, not automated.
- `android/` holds Google's Apache-2.0 template code from Bubblewrap; the Java files keep their license headers.
