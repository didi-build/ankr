# Android app

**Purpose:** Build, install and check the Ankr Android app, a Trusted Web Activity shell around `https://ankr.didi.build` ([ADR 0021](../decisions/0021-android-app-as-trusted-web-activity.md)).

## What is where

| Path                                 | Does                                                                                                               |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------------------ |
| `android/`                           | The Bubblewrap project (Gradle). `twa-manifest.json` is its settings: package, colours, shortcut, key fingerprints |
| `public/.well-known/assetlinks.json` | Tells Chrome that `build.didi.ankr`, signed with the release key, may open the site full screen                    |
| `.github/workflows/android.yml`      | Builds the signed release APK (`ankr-apk` artifact); on main it also publishes it as the latest GitHub release     |
| `test/android-asset-links.test.ts`   | Checks the trust file and `twa-manifest.json` name the same package and fingerprints                               |

## The signing key

- GitHub Actions secrets: `ANKR_KEYSTORE_BASE64` (the PKCS12 keystore, base64) and `ANKR_KEYSTORE_PASSWORD` (store and key password). Key alias `ankr`.
- A backup of the keystore and password is kept by Didi outside the repo. Without it, a lost key means uninstalling and reinstalling the app for the next version.
- Print the fingerprint: `keytool -list -v -keystore ankr-release.keystore -alias ankr | grep SHA256`.

## Build

CI builds on every pull request and main push that changes `android/` or the trust file. To build on a computer with Android Studio's SDK and JDK 17:

```bash
cd android
echo "sdk.dir=$ANDROID_HOME" > local.properties
ANKR_KEYSTORE_PATH=/path/to/ankr-release.keystore ANKR_KEYSTORE_PASSWORD=... ./gradlew assembleRelease
# app/build/outputs/apk/release/app-release.apk
```

Regenerating the project from `twa-manifest.json` (Bubblewrap's `update`) overwrites `app/build.gradle`; keep the `signingConfigs` block marked "Ankr" when you do.

## Install on the phone

1. On the phone, open https://github.com/didi-build/ankr/releases/latest/download/ankr.apk (every merge to main that changes `android/` publishes a new release).
2. Android asks to allow Chrome to install apps: allow it (first time only).
3. Tap **Install**. Ankr's icon appears; the web-app icon can be removed.

## Check

- **Pass:** Ankr opens on Today with no address bar, already signed in.
- **Address bar on top:** Chrome did not accept the trust link. Check `https://ankr.didi.build/.well-known/assetlinks.json` loads, and that its fingerprint matches the APK's (CI prints it). Chrome caches the check: clear Chrome's data for the site or reinstall the app after fixing.
- Google's checker: `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://ankr.didi.build&relation=delegate_permission/common.handle_all_urls`.
