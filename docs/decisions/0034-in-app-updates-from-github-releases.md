# 0034. The Android app updates itself from the GitHub releases, except in a store build

- **Status:** proposed
- **Date:** 2026-12-22
- **Related:** [0021](./0021-android-app-as-trusted-web-activity.md) (the signing key and releases), [0029](./0029-port-the-android-app-to-flutter.md) (the Flutter app and its pre-releases)

## Context

Every new build reached Didi's phone as a link in a chat. Didi asked (2026-12-22) for the app to notice the newest release itself, say so, and download it on a tap. Each build also carried the same version, `0.30.0 (30)`, so nothing could tell which was newer. The repository is public, so its releases can be read without a token. Didi plans to publish on Google Play later, and Play doesn't allow the install permission for an app's own updates.

## Decision

1. **The build number is the CI run number.** `flutter.yml` passes it as the versionCode, and the same number is in the release's tag (`flutter-next-<n>`). CI checks the APK carries it. The version people read is semver with that number last, `0.30.145` (Didi, 2026-12-22): `pubspec.yaml` gives the first two numbers, and the release's title (`Ankr 0.30.145`) tells the app a newer build's version.
2. **The app reads GitHub's release list** (`lib/update/release_feed.dart`), without a token: when it opens, when it comes back after 10 minutes or more, and from Account > Developer > **Check for updates**. It takes the highest build whose release has an asset named exactly `ankr.apk`; `ankr-next.apk`, a different app, never counts.
3. **Nothing downloads without a tap.** A newer build shows as a slim toast over the top of Today (**Download**, closed with × or a swipe up; Didi, 2026-12-22, in place of a tile in the page) and in Account. The tap downloads the APK into the app's cache, checks its size, and opens Android's own installer, where the person confirms. Closing the toast hides that build on Today until the app is opened fresh.
4. **Android guards what gets installed**: it only replaces Ankr with an APK signed with the same key.
5. **Updating itself is a build switch**, `ANKR_SELF_UPDATE=true`, set only for `ankr.apk`. It merges `src/selfUpdate/AndroidManifest.xml` (the install permission and the file provider). The app looks for its own install permission to decide whether to check at all, so a build without the switch never asks GitHub and shows no update row.

## Reasons

- Reading the releases needs no new server route, table or release step. A manifest on the Worker would have to be deployed in step with each APK.
- Android's installer opened with the APK (rather than a silent `PackageInstaller` session) shows progress and an **Open** button while Ankr is being replaced.

## Consequences

- The first build with this has to be installed by hand. After that the app finds the rest.
- The first in-app install asks once to allow installs from Ankr.
- Android may turn off full screen alerts after an update, as before; My rhythm's "Android needs" shows it ([0032](./0032-my-rhythm-day-timeline.md)).
- GitHub sees the phone's IP address when the app checks. No account or food data is sent.
- GitHub allows 60 reads an hour per address without a token. Past it, the check says "Couldn't check" and the next return tries again.
- Renaming `flutter.yml` would restart the run number, and phones refuse a lower versionCode.
- If the repository becomes private, checks stop working and the feed has to move behind the Worker; a GitHub token must never ship in the app.
- For Google Play: build without `ANKR_SELF_UPDATE`, still with a build number above the last one.
