// The channel to the Android app (ADR 0022). Ankr's Android app opens a postMessage channel when
// it shows the page: the page gets a "message" event from the app's own origin carrying a port,
// and posts each new nudge list on it. Elsewhere (a browser, the PWA, an iPhone) no port comes,
// so lists are kept but go nowhere.
//
// The last list is kept, so a port that opens after a log (the app was reopened) still gets it.
// Lists go as JSON text: Chrome hands page messages to the Android app as strings.

import type { NudgeMessage } from "./view/nudges.ts";

/** The origin the Android app's messages carry (its package name, build.didi.ankr). */
export const ANDROID_APP_ORIGIN = "android-app://build.didi.ankr";

/** The part of a message event the channel reads. */
export interface PortOffer {
  origin: string;
  ports: ReadonlyArray<Pick<MessagePort, "postMessage">>;
}

export class NudgeChannel {
  private port: Pick<MessagePort, "postMessage"> | null = null;
  private last: NudgeMessage | null = null;

  /**
   * Takes the port from a message event if it is the Android app's, and sends it the last list.
   * Returns whether the event was the app's offer; any other message is ignored.
   */
  offer(event: PortOffer): boolean {
    const port = event.ports[0];
    if (event.origin !== ANDROID_APP_ORIGIN || port === undefined) return false;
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

/** The page's one channel. */
export const nudgeChannel = new NudgeChannel();

/** Listens for the Android app's port. Call once, at start-up. */
export function listenForAndroidApp(target: Pick<Window, "addEventListener">): void {
  target.addEventListener("message", (event) => {
    nudgeChannel.offer(event);
  });
}
