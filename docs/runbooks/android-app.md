# Android app

**Purpose:** Build, install and check the Ankr Android app, a Trusted Web Activity shell around `https://ankr.didi.build` ([ADR 0021](../decisions/0021-android-app-as-trusted-web-activity.md)).

## What is where

| Path                                         | Does                                                                                                                                                    |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `android/`                                   | The Bubblewrap project (Gradle). `twa-manifest.json` is its settings: package, colours, shortcut, key fingerprints                                      |
| `public/.well-known/assetlinks.json`         | Tells Chrome that `build.didi.ankr`, signed with the release key, may open the site full screen                                                         |
| `.github/workflows/android.yml`              | Builds the signed release APK (`ankr-apk` artifact); on main it also publishes it as the latest GitHub release                                          |
| `test/android-asset-links.test.ts`           | Checks the trust file and `twa-manifest.json` name the same package and fingerprints                                                                    |
| `android/app/src/main/java/build/didi/ankr/` | The app's own code: `LauncherActivity` + `PageLink` open the site and hold the nudge channel; `Nudge*`, `RearmReceiver` and `AlarmActivity` ring nudges |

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

## Settings row and app versions

`src/app/android-app.ts` picks one row for Settings' **Android app** section: **Get the Android app** (Chrome on Android, app not installed), **Open in the Android app** (installed, found with `navigator.getInstalledRelatedApps` through the manifest's `related_applications`), **New app version** (inside an app older than the newest), or nothing (iPhone, computers, the newest app).

The landing page shows the same offer as a toast (**Get it** / **Not now**) wherever Settings would say **Get**; **Not now** hides it for 30 days on that browser (`offerAndroidToast`).

The app opens `/?android=<versionCode>` and its Log food shortcut `/add?android=<versionCode>`; the page keeps the version in `sessionStorage` for that tab only, because the app shares Chrome's `localStorage` with ordinary tabs.

To ship a new app version, bump the versionCode in all of these together (`test/android-app.test.ts` checks them): `android/app/build.gradle` (`versionCode`, `versionName`, `launchUrl`, the shortcut `url`), `android/twa-manifest.json` (`appVersionCode`, `appVersionName`, `startUrl`, the shortcut `url`) and `LATEST_ANDROID_VERSION_CODE` in `src/app/android-app.ts`. The merge publishes the APK and the site in the same push, so older apps see **New app version** once both are out.

## Nudges

The page works out the nudges; the app only rings them ([ADR 0022](../decisions/0022-nudges-ring-on-the-phone.md)).

1. `LauncherActivity` asks once (Android 13+) to show notifications, then `PageLink` opens the site full screen. `PageLink` replaces android-browser-helper's launcher so the app owns Chrome's session, which the channel needs; it has no splash screen.
2. `PageLink` follows Google's `twa-post-message` sample: every launch gets a brand-new Chrome session, the page opens on it at once, and only after the page loads does it ask for a postMessage channel posting as the site's own origin (falling back to `android-app://build.didi.ankr`). Chrome checks `assetlinks.json`'s `delegate_permission/common.use_as_origin` itself. A session is never reused, because on some Chrome versions a channel never works again once its page reloaded ([Chromium 533785362](https://issues.chromium.org/issues/533785362)). When the channel opens, the app posts `{"type":"ankr.hello","version":1}`; the page answers on the port it got. The step log's first line names Chrome's version.
3. The page posts the list as a JSON string, `{"type":"ankr.nudges","version":1,"nudges":[...],"tomorrowMorning":{...}}`. `NudgeAlarms.replace` arms one exact alarm per nudge (`USE_EXACT_ALARM`). The same list again changes nothing; a new list cancels the old alarms, the snooze and the showing nudge. `RearmReceiver` arms the stored list again after a reboot or an app update.
4. A nudge shows as notification id 1 in the **Nudges** channel (high importance, no badge on the icon). On a locked phone it opens full screen (`AlarmActivity`, `USE_FULL_SCREEN_INTENT`). **Log food** opens `/add`, tapping it opens `/`, **Going to bed** opens `/?bed=<day>` (the day is the start of the nudge id), **In 30 min** rings it again 30 minutes later without that button. Opening Ankr clears the showing nudge (and the icon's badge).

The channel only exists while Ankr is open in the app: a log made in plain Chrome reaches the alarms the next time the app opens.

**Check on the phone:** long-press Ankr's icon, **Test nudge**. A sample nudge rings 10 seconds later; lock the phone first to see it full screen. Its text says whether full screen is on, when the last list arrived, and the last steps of the link to the page, with times (`open` and `list received` are good). Open Ankr once first, so the page can send a list.

- **No notification:** Settings > Apps > Ankr > Notifications must be on.
- **Heads-up but never full screen on a locked phone:** Android 14+ has a per-app switch (the test text says `Full screen: off`). **Test nudge** opens it when it is off.
- **Link says `Chrome refused the channel`:** check `PostMessageService` is in the manifest and `assetlinks.json` lists `use_as_origin` for the release key.
- **Link says `refused`:** `assetlinks.json` lacks `use_as_origin`, or Chrome cached the old file: clear Chrome's data for the site or reinstall the app.

## Install on the phone

1. On the phone, open https://github.com/didi-build/ankr/releases/latest/download/ankr.apk (every merge to main that changes `android/` publishes a new release).
2. Android asks to allow Chrome to install apps: allow it (first time only).
3. Tap **Install**. Ankr's icon appears; the web-app icon can be removed.

## Check

- **Pass:** Ankr opens on Today with no address bar, already signed in.
- **Address bar on top:** Chrome did not accept the trust link. Check `https://ankr.didi.build/.well-known/assetlinks.json` loads, and that its fingerprint matches the APK's (CI prints it). Chrome caches the check: clear Chrome's data for the site or reinstall the app after fixing.
- Google's checker: `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://ankr.didi.build&relation=delegate_permission/common.handle_all_urls`.
