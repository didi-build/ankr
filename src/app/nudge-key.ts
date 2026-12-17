// The Android app's key to its nudge list (ADR 0025). The app makes a random key, keeps it, and
// opens the site with `#nudgeKey=<key>` until a fetch with it works. The page, signed in, registers
// the key (POST /api/nudges/keys); from then on the app fetches GET /api/nudges itself, so its
// alarms follow every log without the page.
//
// Only a page the Android app opened takes a key: Chrome sets that page's referrer to
// android-app://build.didi.ankr. A link from anywhere else carrying a key is dropped, so nobody can
// plant their own key to read this account's nudges.

import { APP_REFERRER } from "./android-app.ts";

const KEY_PARAM = "nudgeKey";
/** sessionStorage: the key waiting to be registered once the person is signed in. */
export const NUDGE_KEY_KEY = "ankr.nudgeKey";
/** sessionStorage: how the last registration went, in plain words, for Settings. */
export const NUDGE_KEY_STATUS = "ankr.nudgeKeyStatus";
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
  if (!referrer.startsWith(APP_REFERRER)) {
    storage.setItem(NUDGE_KEY_STATUS, "a key from outside the app was ignored");
  } else if (KEY_PATTERN.test(key)) {
    storage.setItem(NUDGE_KEY_KEY, key);
    storage.setItem(NUDGE_KEY_STATUS, "key received, connecting");
  }
  hash.delete(KEY_PARAM);
  const rest = hash.toString();
  return url.pathname + url.search + (rest ? `#${rest}` : "");
}

/** What registers a key: `AnkrApi.registerNudgeKey`. */
export interface NudgeKeyApi {
  registerNudgeKey(key: string): Promise<void>;
}

/** Registers a waiting key, once. Failures keep it, so the next page load tries again. */
export async function registerNudgeKey(
  api: NudgeKeyApi,
  storage: Store,
): Promise<void> {
  const key = storage.getItem(NUDGE_KEY_KEY);
  if (key === null) return;
  try {
    await api.registerNudgeKey(key);
    storage.removeItem(NUDGE_KEY_KEY);
    storage.setItem(NUDGE_KEY_STATUS, "connected");
  } catch {
    storage.setItem(NUDGE_KEY_STATUS, "couldn’t connect yet, will retry");
  }
}
