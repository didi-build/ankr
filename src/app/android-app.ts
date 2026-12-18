// The Android app (a Trusted Web Activity shell, ADR 0021) and the web app it wraps.
//
// Settings › Account › Developer shows one Android row, picked by androidAppRow():
// - in Chrome on Android without the app: get it (the APK from the latest release);
// - in Chrome on Android with the app installed: open it (an intent link);
// - inside an older Android app: update it (the same APK link);
// - inside the newest Android app: its version, with Test nudge and Developer log (ADR 0027);
// - anywhere else (iPhone, a computer): nothing.
//
// From version 19 the app also says which Android permissions it has (`&perms=`, ADR 0027), so
// My rhythm can ask for a missing one through the app (`ankr://permission/...`).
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
export const LATEST_ANDROID_VERSION_CODE = 21;

/** Always the newest APK: .github/workflows/android.yml publishes each main build as a release. */
export const ANDROID_APK_URL =
  "https://github.com/didi-build/ankr/releases/latest/download/ankr.apk";

/** Opens the site in the installed Android app (its https intent filter), from Chrome. */
export const ANDROID_OPEN_URL = `intent://ankr.didi.build/#Intent;scheme=https;package=${ANDROID_PACKAGE};end`;

/** Rings a test nudge in 10 seconds, with the alarm settings. Only the app from version 19. */
export const ANDROID_TEST_NUDGE_URL = `intent://test-nudge#Intent;scheme=ankr;package=${ANDROID_PACKAGE};end`;
export const TEST_NUDGE_FROM_VERSION = 19;

/**
 * Asks Android for what a channel needs, through the app (from version 19): notifications opens
 * Android's pop-up; alarms opens Display over other apps, then Full screen notifications. The app
 * then reopens `/settings?android=<v>&perms=<list>`.
 */
export const androidPermissionUrl = (channel: "notifications" | "alarms") =>
  `intent://permission/${channel}#Intent;scheme=ankr;package=${ANDROID_PACKAGE};end`;

/**
 * Opens the Android app's developer log (DevLogActivity): recent nudge steps, permissions and the
 * last crash, with a Copy button. Only the app from version 17 answers it.
 */
export const ANDROID_DEV_LOG_URL = `intent://dev-log#Intent;scheme=ankr;package=${ANDROID_PACKAGE};end`;

/** sessionStorage key for the Android app's versionCode, set only inside the app. */
export const ANDROID_VERSION_KEY = "ankr.androidAppVersion";
/** sessionStorage key for the permissions the app last said it has (comma-separated). */
export const ANDROID_PERMS_KEY = "ankr.androidPerms";

const LAUNCH_PARAM = "android";
const PERMS_PARAM = "perms";

/** An Android permission the app reports: `notifications`, `overlay`, `fullscreen`, `exact`. */
export type AndroidPermission = "notifications" | "overlay" | "fullscreen" | "exact";
export const APP_REFERRER = `android-app://${ANDROID_PACKAGE}`;

export type AndroidAppRow =
  | { kind: "get"; href: string }
  | { kind: "open"; href: string }
  | { kind: "update"; href: string }
  | { kind: "current"; version: number; devLogHref: string; testNudgeHref?: string }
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
    if (f.appVersion < LATEST_ANDROID_VERSION_CODE) {
      return { kind: "update", href: ANDROID_APK_URL };
    }
    return {
      kind: "current",
      version: f.appVersion,
      devLogHref: ANDROID_DEV_LOG_URL,
      ...(f.appVersion >= TEST_NUDGE_FROM_VERSION
        ? { testNudgeHref: ANDROID_TEST_NUDGE_URL }
        : {}),
    };
  }
  if (!f.onAndroid) return { kind: "none" };
  return f.appInstalled
    ? { kind: "open", href: ANDROID_OPEN_URL }
    : { kind: "get", href: ANDROID_APK_URL };
}

/**
 * Reads the launch marks (`?android=<versionCode>`, `&perms=<list>`, the android-app referrer) and
 * remembers them. Returns the URL without those parameters when it had one, so the caller can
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
    const perms = url.searchParams.get(PERMS_PARAM);
    if (perms !== null) {
      storage.setItem(ANDROID_PERMS_KEY, perms);
      url.searchParams.delete(PERMS_PARAM);
    }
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

/**
 * The permissions the Android app last reported, or undefined when it never did (plain Chrome, a
 * computer, or an app older than version 19): then nothing is known and nothing is asked.
 */
export function storedAndroidPerms(
  storage: Pick<Storage, "getItem">,
): ReadonlySet<AndroidPermission> | undefined {
  const raw = storage.getItem(ANDROID_PERMS_KEY);
  if (raw === null) return undefined;
  const known = new Set<string>(["notifications", "overlay", "fullscreen", "exact"]);
  return new Set(
    raw
      .split(",")
      .map((p) => p.trim())
      .filter((p): p is AndroidPermission => known.has(p)),
  );
}

/** Whether a channel has what it needs: alarms need both the banner and the full screen. */
export function channelAllowed(
  perms: ReadonlySet<AndroidPermission>,
  channel: "notifications" | "alarms",
): boolean {
  return channel === "notifications"
    ? perms.has("notifications")
    : perms.has("overlay") && perms.has("fullscreen");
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
