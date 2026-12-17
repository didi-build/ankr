// The app's entry: index.html loads it at every path (Cloudflare serves index.html for any page
// navigation that matches no file, wrangler.jsonc `not_found_handling`).

import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { BrowserRouter } from "react-router-dom";
import { App } from "./App.tsx";
import { noteAndroidLaunch } from "./android-app.ts";
import { takeNudgeKey } from "./nudge-key.ts";
import { startPageSplash } from "./splash.ts";

// First: index.html's splash hands its tide to the real loading progress (ADR 0024).
startPageSplash(document);

// Opened by the Android app (?android=<versionCode>): remember that for this tab, then drop the
// parameter from the address before the router reads it.
try {
  const tidy = noteAndroidLaunch(location.href, document.referrer, sessionStorage);
  if (tidy) history.replaceState(history.state, "", tidy);
  // The app's nudge key (#nudgeKey=, ADR 0025): kept for Today to register, never left in the
  // address.
  const withoutKey = takeNudgeKey(location.href, document.referrer, sessionStorage);
  if (withoutKey) history.replaceState(history.state, "", withoutKey);
} catch {
  // Storage blocked: the app still works, Settings just shows no Android row.
}

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <BrowserRouter>
      <App />
    </BrowserRouter>
  </StrictMode>,
);

// The service worker (./sw.ts): opens the app offline, and lets Chrome offer to install it.
// Production builds only, so the dev server never serves stale files.
if (import.meta.env.PROD && "serviceWorker" in navigator) {
  void navigator.serviceWorker.register("/sw.js");
}
