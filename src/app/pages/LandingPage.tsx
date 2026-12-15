// The landing page (screens/landing/LandingScreen.tsx): at `/` for signed-out visitors, and at
// `/privacy` for anyone, scrolled to its privacy section (Settings links there).

import { useEffect, useState } from "react";
import { LandingScreen } from "../../../screens/landing/LandingScreen.js";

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
  const contactEmail = usePrivacyContact();
  useEffect(() => {
    const target = focus ?? (location.hash === "#privacy" ? "privacy" : undefined);
    if (target) document.getElementById(target)?.scrollIntoView({ block: "start" });
  }, [focus]);
  return <LandingScreen contactEmail={contactEmail} />;
}
