// The Android app (a Trusted Web Activity shell, ADR 0021) and the web app it wraps.
//
// Settings shows one Android row, picked by androidAppRow():
// - in Chrome on Android without the app: "Get the Android app" (the APK from the latest release);
// - in Chrome on Android with the app installed: "Open in the Android app" (an intent link);
// - inside an older Android app: "New app version" (the same APK link);
// - inside the newest Android app: "Alarm while using the phone", which opens Android's "Display
//   over other apps" switch for Ankr (the app's OverlaySettingsActivity, ADR 0026);
// - anywhere else (iPhone, a computer): nothing.
//
// The app opens https://ankr.didi.build/?android=<versionCode> (android/app/build.gradle), and on
// its first launch Chrome also sets document.referrer to android-app://build.didi.ankr/. Either
// marks this tab as the app's. The version goes in sessionStorage, not localStorage: the app
// shares Chrome's storage, so localStorage would mark plain Chrome tabs as the app too. The
// Log food shortcut opens /add?android=<versionCode> for the same reason.

export const ANDROID_PACKAGE = "build.didi.ankr";

/**
 * The newest Android app's versionCode: android/twa-manifest.json `appVersionCode` and
 * android/app/build.gradle `versionCode` (test/android-app.test.ts keeps all three equal). Main
 * publishes that build as the latest release, so this site and the APK link agree.
 */
export const LATEST_ANDROID_VERSION_CODE = 18;

/** Always the newest APK: .github/workflows/android.yml publishes each main build as a release. */
export const ANDROID_APK_URL =
  "https://github.com/didi-build/ankr/releases/latest/download/ankr.apk";

/** Opens the site in the installed Android app (its https intent filter), from Chrome. */
export const ANDROID_OPEN_URL = `intent://ankr.didi.build/#Intent;scheme=https;package=${ANDROID_PACKAGE};end`;

/**
 * Opens the Android app's alarm settings step (OverlaySettingsActivity), which shows Android's
 * "Display over other apps" switch for Ankr. Only the app from version 15 answers it.
 */
export const ANDROID_ALARM_SETTINGS_URL = `intent://alarm-settings#Intent;scheme=ankr;package=${ANDROID_PACKAGE};end`;

/**
 * Opens the Android app's developer log (DevLogActivity): recent nudge steps, permissions and the
 * last crash, with a Copy button. Only the app from version 17 answers it.
 */
export const ANDROID_DEV_LOG_URL = `intent://dev-log#Intent;scheme=ankr;package=${ANDROID_PACKAGE};end`;

/** sessionStorage key for the Android app's versionCode, set only inside the app. */
export const ANDROID_VERSION_KEY = "ankr.androidAppVersion";

const LAUNCH_PARAM = "android";
export const APP_REFERRER = `android-app://${ANDROID_PACKAGE}`;

export type AndroidAppRow =
  | { kind: "get"; href: string }
  | { kind: "open"; href: string }
  | { kind: "update"; href: string }
  | { kind: "alarm"; href: string; devLogHref: string }
  | { kind: "none" };

export interface AndroidAppFacts {
  /** The browser runs on Android (user agent). */
  onAndroid: boolean;
  /** The Android app's versionCode when this page runs inside it, else undefined. */
  appVersion: number | undefined;
  /** Chrome reports the Android app as installed (navigator.getInstalledRelatedApps). */
  appInstalled: boolean;
}

/** Which Android row Settings shows. Pure, so every case is tested. */
export function androidAppRow(f: AndroidAppFacts): AndroidAppRow {
  if (f.appVersion !== undefined) {
    return f.appVersion < LATEST_ANDROID_VERSION_CODE
      ? { kind: "update", href: ANDROID_APK_URL }
      : {
          kind: "alarm",
          href: ANDROID_ALARM_SETTINGS_URL,
          devLogHref: ANDROID_DEV_LOG_URL,
        };
  }
  if (!f.onAndroid) return { kind: "none" };
  return f.appInstalled
    ? { kind: "open", href: ANDROID_OPEN_URL }
    : { kind: "get", href: ANDROID_APK_URL };
}

/**
 * Reads the launch marks (`?android=<versionCode>`, the android-app referrer) and remembers the
 * version. Returns the URL without the `android` parameter when it had one, so the caller can
 * tidy the address; otherwise undefined.
 */
export function noteAndroidLaunch(
  href: string,
  referrer: string,
  storage: Pick<Storage, "getItem" | "setItem">,
): string | undefined {
  const url = new URL(href);
  const version = Number(url.searchParams.get(LAUNCH_PARAM));
  if (Number.isInteger(version) && version > 0) {
    storage.setItem(ANDROID_VERSION_KEY, String(version));
    url.searchParams.delete(LAUNCH_PARAM);
    return url.pathname + url.search + url.hash;
  }
  // An app launched before it sent its version (versionCode 1) is still the app.
  if (
    referrer.startsWith(APP_REFERRER) &&
    storage.getItem(ANDROID_VERSION_KEY) === null
  ) {
    storage.setItem(ANDROID_VERSION_KEY, "1");
  }
  return undefined;
}

/** The remembered versionCode, when this browser is the Android app's. */
export function storedAndroidVersion(
  storage: Pick<Storage, "getItem">,
): number | undefined {
  const version = Number(storage.getItem(ANDROID_VERSION_KEY));
  return Number.isInteger(version) && version > 0 ? version : undefined;
}

interface RelatedApp {
  platform: string;
  id?: string;
}

/** Chrome on Android: is build.didi.ankr installed? (manifest related_applications). */
export async function isAndroidAppInstalled(nav: Navigator): Promise<boolean> {
  const getApps = (
    nav as Navigator & { getInstalledRelatedApps?: () => Promise<RelatedApp[]> }
  ).getInstalledRelatedApps;
  if (!getApps) return false;
  try {
    const apps = await getApps.call(nav);
    return apps.some((app) => app.id === ANDROID_PACKAGE);
  } catch {
    return false;
  }
}

export const isAndroidBrowser = (userAgent: string) => /\bAndroid\b/.test(userAgent);

/** localStorage key: when the landing page's Android toast was last dismissed (ms since epoch). */
export const ANDROID_TOAST_DISMISSED_KEY = "ankr.androidToastDismissedAt";

/** After "Not now", the landing page stays quiet about the Android app this long. */
export const ANDROID_TOAST_QUIET_MS = 30 * 24 * 60 * 60 * 1000;

/** The landing page offers the Android app only where Settings would say "Get", and not again
 * within ANDROID_TOAST_QUIET_MS of a "Not now". */
export function offerAndroidToast(
  row: AndroidAppRow,
  dismissedAt: number | undefined,
  now: number,
): boolean {
  if (row.kind !== "get") return false;
  return dismissedAt === undefined || now - dismissedAt >= ANDROID_TOAST_QUIET_MS;
}
