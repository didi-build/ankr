// Is a newer version of the app deployed than the one running? Asked on pull to refresh
// (./rubber-band.ts), so a deploy shows up without closing and reopening the app (Didi,
// 2026-12-17: Settings' "update the Android app" row only appears once the page itself is new).
//
// A deploy changes the hashed files the app page loads (Vite's /assets/name-HASH.js). The running
// page's list is compared with the server's current page; the service worker lets this request
// through untouched (BUILD_CHECK_PARAM in ./sw-cache.ts). The comparison is pure and unit-tested.

import { BUILD_CHECK_PARAM, assetsIn } from "./sw-cache.ts";

/**
 * True when the deployed page loads different hashed files than the running one. A running page
 * with no hashed files (the dev server, the one-file prototype) never counts as out of date.
 */
export function isNewerDeploy(runningHtml: string, deployedHtml: string): boolean {
  const running = assetsIn(runningHtml);
  if (running.length === 0) return false;
  const deployed = assetsIn(deployedHtml);
  if (deployed.length === 0) return false;
  const now = new Set(running);
  return deployed.length !== running.length || deployed.some((path) => !now.has(path));
}

/** Asks the server for its current app page; false when offline or on any error. */
export async function newerDeployAvailable(): Promise<boolean> {
  try {
    const response = await fetch(`/?${BUILD_CHECK_PARAM}=${Date.now()}`, {
      cache: "no-store",
      credentials: "same-origin",
    });
    if (!response.ok) return false;
    return isNewerDeploy(document.documentElement.outerHTML, await response.text());
  } catch {
    return false;
  }
}
