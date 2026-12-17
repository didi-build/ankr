// The channel to the Android app (ADR 0022). Ankr's Android app opens a postMessage channel when
// it shows the page: the page gets a "message" event from the app's own origin carrying a port,
// and posts each new nudge list on it. Elsewhere (a browser, the PWA, an iPhone) no port comes,
// so lists are kept but go nowhere.
//
// Chrome lets the app post either as its own origin (android-app://build.didi.ankr) or as an
// origin the site vouches for in assetlinks.json (use_as_origin): the site's own. On Didi's phone
// (Chrome, 2026-12-16) it refused the first, so the app posts as the site and the page accepts both.
//
// The last list is kept, so a port that opens after a log (the app was reopened) still gets it.
// Lists go as JSON text: Chrome hands page messages to the Android app as strings.

import type { NudgeMessage } from "./view/nudges.ts";

/** The origin the Android app's messages carry (its package name, build.didi.ankr). */
export const ANDROID_APP_ORIGIN = "android-app://build.didi.ankr";

/** The part of a message event the channel reads. */
export interface PortOffer {
  origin: string;
  data?: unknown;
  ports: ReadonlyArray<Pick<MessagePort, "postMessage">>;
}

export class NudgeChannel {
  /** @param siteOrigin the page's own origin, which the app may also post as. */
  private readonly siteOrigin: string | null;

  constructor(siteOrigin: string | null = null) {
    this.siteOrigin = siteOrigin;
  }

  private port: Pick<MessagePort, "postMessage"> | null = null;
  private last: NudgeMessage | null = null;

  /**
   * Takes the port from a message event if it is the Android app's, and sends it the last list.
   * Returns whether the event was the app's offer; any other message is ignored.
   */
  offer(event: PortOffer): boolean {
    const port = event.ports[0];
    const fromApp =
      event.origin === ANDROID_APP_ORIGIN ||
      (this.siteOrigin !== null && event.origin === this.siteOrigin);
    if (port === undefined) return false;
    if (!fromApp) {
      // Tell the app which origin it came as, so a mismatch shows in its Test nudge log. Only the
      // origin goes back, never a list.
      if (isAppHello(event.data)) {
        port.postMessage(
          JSON.stringify({ type: "ankr.refused", origin: event.origin }),
        );
      }
      return false;
    }
    this.port = port;
    if (this.last !== null) port.postMessage(JSON.stringify(this.last));
    return true;
  }

  /** Hands a new list to the Android app, now if its port is open, otherwise when it opens. */
  send(message: NudgeMessage): void {
    this.last = message;
    this.port?.postMessage(JSON.stringify(message));
  }
}

/** The Android app's hello, {"type":"ankr.hello"} as JSON text. */
function isAppHello(data: unknown): boolean {
  if (typeof data !== "string") return false;
  try {
    return (JSON.parse(data) as { type?: unknown }).type === "ankr.hello";
  } catch {
    return false;
  }
}

/** The page's one channel. */
export const nudgeChannel = new NudgeChannel(
  typeof location === "undefined" ? null : location.origin,
);

/** Listens for the Android app's port. Call once, at start-up. */
export function listenForAndroidApp(target: Pick<Window, "addEventListener">): void {
  target.addEventListener("message", (event) => {
    nudgeChannel.offer(event);
  });
}
