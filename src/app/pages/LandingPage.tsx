// The landing page (screens/landing/LandingScreen.tsx): at `/` for signed-out visitors, and at
// `/privacy` for anyone, scrolled to its privacy section (Settings links there).

import { useEffect } from "react";
import { LandingScreen } from "../../../screens/landing/LandingScreen.js";

export function LandingPage({ focus }: { focus?: "privacy" }) {
  useEffect(() => {
    const target = focus ?? (location.hash === "#privacy" ? "privacy" : undefined);
    if (target) document.getElementById(target)?.scrollIntoView({ block: "start" });
  }, [focus]);
  return <LandingScreen />;
}
