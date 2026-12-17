// The landing page (screens/landing/LandingScreen.tsx): at `/` for signed-out visitors, and at
// `/privacy` for anyone, scrolled to its privacy section (Settings links there).
//
// In Chrome on Android without the Android app, a toast offers it (ADR 0021); "Not now" keeps
// it away for 30 days on this browser (offerAndroidToast in src/app/android-app.ts).

import { useEffect, useState } from "react";
import { LandingScreen } from "../../../screens/landing/LandingScreen.js";
import { ANDROID_TOAST_DISMISSED_KEY, offerAndroidToast } from "../android-app.ts";
import { useAndroidAppRow } from "../use-android-app-row.ts";
import { useSplashReady } from "../splash.ts";

function readDismissedAt(): number | undefined {
  try {
    const value = Number(localStorage.getItem(ANDROID_TOAST_DISMISSED_KEY));
    return value > 0 ? value : undefined;
  } catch {
    return undefined;
  }
}

/** The privacy contact from the Worker (src/worker/privacy.ts); undefined until known or unset. */
function usePrivacyContact(): string | undefined {
  const [email, setEmail] = useState<string>();
  useEffect(() => {
    let live = true;
    fetch("/api/privacy/contact")
      .then((answer) => (answer.ok ? answer.json() : null))
      .then((body: { email?: string | null } | null) => {
        if (live && body?.email) setEmail(body.email);
      })
      .catch(() => undefined);
    return () => {
      live = false;
    };
  }, []);
  return email;
}

export function LandingPage({ focus }: { focus?: "privacy" }) {
  useSplashReady(true);
  const contactEmail = usePrivacyContact();
  const android = useAndroidAppRow();
  const [dismissedAt, setDismissedAt] = useState(readDismissedAt);
  useEffect(() => {
    const target = focus ?? (location.hash === "#privacy" ? "privacy" : undefined);
    if (target) document.getElementById(target)?.scrollIntoView({ block: "start" });
  }, [focus]);
  const dismiss = () => {
    const now = Date.now();
    try {
      localStorage.setItem(ANDROID_TOAST_DISMISSED_KEY, String(now));
    } catch {
      // Storage blocked: hide it for this visit only.
    }
    setDismissedAt(now);
  };
  const offer =
    android.kind === "get" && offerAndroidToast(android, dismissedAt, Date.now());
  return (
    <LandingScreen
      contactEmail={contactEmail}
      androidApp={offer ? { href: android.href, onDismiss: dismiss } : undefined}
    />
  );
}
