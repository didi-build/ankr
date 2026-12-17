// The Android app's key to its nudge list (ADR 0025). The app makes a random key, keeps it, and
// opens the site with `#nudgeKey=<key>` until a fetch with it works. The page, signed in, registers
// the key (POST /api/nudges/keys); from then on the app fetches GET /api/nudges itself, so its
// alarms follow every log without the page.
//
// The page registers a key by itself only when Chrome says the Android app opened it (referrer
// android-app://build.didi.ankr). Otherwise the key waits for a tap on Settings' Connect nudges, so a
// link from anywhere else can't quietly plant someone else's key on this account.

import { APP_REFERRER } from "./android-app.ts";

const KEY_PARAM = "nudgeKey";
/** sessionStorage: the key waiting to be registered once the person is signed in. */
export const NUDGE_KEY_KEY = "ankr.nudgeKey";
/** sessionStorage: how the last registration went, in plain words, for Settings. */
export const NUDGE_KEY_STATUS = "ankr.nudgeKeyStatus";
/** sessionStorage: "1" when the waiting key may be registered without a tap (the app opened us). */
const NUDGE_KEY_AUTO = "ankr.nudgeKeyAuto";
const KEY_PATTERN = /^[A-Za-z0-9_-]{43}$/;

type Store = Pick<Storage, "getItem" | "setItem" | "removeItem">;

/**
 * Takes the app's key from the address. Returns the address without it (to replace the current
 * one), or undefined when there was none.
 */
export function takeNudgeKey(
  href: string,
  referrer: string,
  storage: Store,
): string | undefined {
  const url = new URL(href);
  const hash = new URLSearchParams(url.hash.slice(1));
  const key = hash.get(KEY_PARAM);
  if (key === null) return undefined;
  if (KEY_PATTERN.test(key)) {
    const fromApp = referrer.startsWith(APP_REFERRER);
    storage.setItem(NUDGE_KEY_KEY, key);
    storage.setItem(NUDGE_KEY_AUTO, fromApp ? "1" : "0");
    storage.setItem(
      NUDGE_KEY_STATUS,
      fromApp ? "connecting" : "tap Connect nudges to finish",
    );
  }
  hash.delete(KEY_PARAM);
  const rest = hash.toString();
  return url.pathname + url.search + (rest ? `#${rest}` : "");
}

/** What registers a key: `AnkrApi.registerNudgeKey`. */
export interface NudgeKeyApi {
  registerNudgeKey(key: string): Promise<void>;
}

/** True while a key waits to be registered. */
export function hasWaitingNudgeKey(storage: Pick<Storage, "getItem">): boolean {
  return storage.getItem(NUDGE_KEY_KEY) !== null;
}

/**
 * Registers a waiting key, once: by itself when the app opened the page, otherwise only when
 * `tapped` (Connect nudges). Failures keep it, so the next try works. True once registered.
 */
export async function registerNudgeKey(
  api: NudgeKeyApi,
  storage: Store,
  tapped = false,
): Promise<boolean> {
  const key = storage.getItem(NUDGE_KEY_KEY);
  if (key === null) return false;
  if (!tapped && storage.getItem(NUDGE_KEY_AUTO) !== "1") return false;
  try {
    await api.registerNudgeKey(key);
    storage.removeItem(NUDGE_KEY_KEY);
    storage.removeItem(NUDGE_KEY_AUTO);
    storage.setItem(NUDGE_KEY_STATUS, "connected");
    return true;
  } catch {
    storage.setItem(NUDGE_KEY_STATUS, "couldn’t connect, try again");
    return false;
  }
}
