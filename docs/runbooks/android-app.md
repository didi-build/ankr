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

The server works out the nudges; the app only rings them ([ADR 0022](../decisions/0022-nudges-ring-on-the-phone.md), [ADR 0025](../decisions/0025-nudge-list-from-the-server.md)).

1. `LauncherActivity` asks once (Android 13+) to show notifications, then `PageLink` opens the site full screen on a new Chrome session. It has no splash screen.
2. The app makes its own key once (`NudgeStore.key`). Until a fetch with it works, launches open `/api/nudges/connect?key=<key>&next=<page>` full screen: Chrome sends the session cookie, the Worker lets the key read the signed-in person's nudges, and redirects to the page.
3. `NudgeFetch` fetches `GET /api/nudges?tz=` with `Authorization: Bearer <key>` when Ankr opens, every 15 minutes while the phone is awake, and right before a nudge rings (a nudge the fresh list no longer has is skipped; with no signal it rings anyway). The list is the whole day, past nudges included. `NudgeAlarms.replace` arms one exact alarm per nudge still to come (`USE_EXACT_ALARM`). The same list again changes nothing; a new list cancels the old alarms, the snooze and the showing nudge. `RearmReceiver` arms the stored list and the fetches again after a reboot or an app update.
4. Each nudge is an Android alarm clock (`setAlarmClock`): the status bar shows the alarm icon and the next nudge's time ([ADR 0026](../decisions/0026-nudges-ring-like-alarms.md)). How it shows follows My rhythm, the `alerts` in the list ([ADR 0028](../decisions/0028-android-alerts-banner-pinned-and-channels.md)):
   - **Alarms on:** notification id 1 on an `alarm-…` channel (alarm sound on the alarm volume, vibration, as set), repeating for up to 1 minute, then quiet (`nudges-quiet`). Locked: the anchor screen (`AlarmActivity`, full-screen intent). In use with **Display over other apps** on: the large banner over the app (`BannerOverlay`) instead of a pop-up. With **Start quiet then louder** on (app v20), the app plays the alarm itself (`AlarmSound`), from 10% of the alarm volume to full over 30 seconds, while the banner or the anchor screen shows.
   - **Alarms off, Notifications on:** a plain notification on a `note-…` channel, as a pop-up and/or in the bar.
   - **Keep it pinned:** an ongoing "Ankr · pinned" notification with the gap until a log or a snooze.
   - **Nudges off:** nothing rings. A list without `alerts` (older server) rings as alarms.
5. The banner and the anchor screen show the live gap since the last log (`since`); the banner's rope has a knot per log today (`logs`). Dragging down logs food (opens `/add`, after unlocking). A swipe up or sideways on the banner, or **In 30 min** on the anchor screen, snoozes for My rhythm's snooze length; late in the evening **Going to bed** opens `/?bed=<day>` instead. **Not now** (or Back) stops the ringing and keeps the nudge quiet in the bar (or pinned). Opening Ankr stops the ringing; Log food from a nudge clears it.
6. My rhythm asks for permissions through `ankr://permission/notifications` and `ankr://permission/alarms` (`PermissionActivity`), and every page the app opens carries `&perms=` (granted ones from `notifications`, `overlay`, `fullscreen`, `exact`).

**Check on the phone:** Settings > My rhythm > Account > **Test nudge** (or long-press Ankr's icon, **Test nudge**). A sample nudge rings 10 seconds later the way My rhythm says: stay in an app to see the banner, or lock the phone to see the anchor screen. It shows the gap since your last log. The **Developer log** has the details (`fetched N nudges` is good; the count includes tomorrow's 9:30). Open Ankr once from its icon while signed in first, so the key gets connected.

- **No notification:** Settings > Apps > Ankr > Notifications must be on.
- **Heads-up but never full screen on a locked phone:** Android 14+ has a per-app switch (the Developer log says `full screen: off`). Turning **Alarms** on in My rhythm opens it.
- **Fetches say `not connected yet`:** the key isn't registered. Check the log has `opened Ankr through the connect step`, that you were signed in at that moment (signed out, Ankr opens sign-in; sign in, then swipe Ankr away and open it again), and that Ankr was opened from its icon, not resumed from recents.
- **Anything odd:** Account > Developer > **Developer log** shows the app version, the switches nudges need, the next alarm, the stored list, the recent steps (fetches, rings, the alarm screen opening and drawing) and the last crash. **Copy** puts it all on the clipboard to paste into a chat.
- **No sound:** the alarm volume is down, or Do Not Disturb doesn't allow alarms. Settings > Apps > Ankr > Notifications lists the nudge channels and their sounds.
- **Only a banner while using the phone:** turn on **Display over other apps** for Ankr (from app version 19, turning on **Alarms** in My rhythm asks for it; a "Grant permission" line shows when it is missing).
- **Fetches say `fetch failed`:** no signal or the server is down. The alarms already armed still ring.

## Updates (Flutter app)

Each merge to main that changes `app/` publishes `flutter-next-<build>`. Ankr on the phone finds it when opened (or from Account > Developer > **Check for updates**), and **Download** on Today's toast gets it and opens Android's installer ([ADR 0034](../decisions/0034-in-app-updates-from-github-releases.md)).

- **First time:** Android asks to allow installs from Ankr. Allow it, go back, and tap **Install** if the installer closed.
- **No toast for a build that is out:** Account shows the installed version, its last part the build number; builds before this feature say `v0.30.0 (30)` and need one install by hand from the [releases page](https://github.com/didi-build/ankr/releases) (`ankr.apk`, not `ankr-next.apk`).
- **"Couldn't check":** no signal, or GitHub's hourly limit for the network. Try again later.

## Install on the phone

1. On the phone, open https://github.com/didi-build/ankr/releases/latest/download/ankr.apk (every merge to main that changes `android/` publishes a new release).
2. Android asks to allow Chrome to install apps: allow it (first time only).
3. Tap **Install**. Ankr's icon appears; the web-app icon can be removed.

## Check

- **Pass:** Ankr opens on Today with no address bar, already signed in.
- **Address bar on top:** Chrome did not accept the trust link. Check `https://ankr.didi.build/.well-known/assetlinks.json` loads, and that its fingerprint matches the APK's (CI prints it). Chrome caches the check: clear Chrome's data for the site or reinstall the app after fixing.
- Google's checker: `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://ankr.didi.build&relation=delegate_permission/common.handle_all_urls`.
