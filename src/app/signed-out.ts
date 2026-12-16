// Where a visitor goes when the API says they are signed out (ADR 0012, the landing page).
//
//   /            in a browser tab: the landing page, in place, Ankr's front door
//   /            in the installed app (the web app on the home screen, or the Android app):
//                sign-in, because someone who installed Ankr doesn't need the pitch again
//   anything else (for example /add from the Log food shortcut)  sign-in, then the app

export type SignedOutView = "landing" | "signin";

/** What a signed-out visitor sees at `pathname`; `installed` when Ankr runs as an installed app. */
export function signedOutView(pathname: string, installed = false): SignedOutView {
  return pathname === "/" && !installed ? "landing" : "signin";
}

/**
 * True inside the installed web app (display-mode standalone) or the Android app (a version noted
 * by noteAndroidLaunch in src/app/android-app.ts, or its first-launch referrer).
 */
export function runsInstalled(env: {
  standalone: boolean;
  androidAppVersion: number | undefined;
  referrer: string;
}): boolean {
  return (
    env.standalone ||
    env.androidAppVersion !== undefined ||
    env.referrer.startsWith("android-app://")
  );
}
