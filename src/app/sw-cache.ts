// The service worker's caching rules (ADR 0014), as pure functions so they are tested without a
// browser (test/app-sw-cache.test.ts). The worker itself (./sw.ts) only wires them to the Cache API.
//
//   /api/*, /gallery, other sites   "network"    never touched: data and sign-in always go to the
//                                                server (the offline queue comes in its own change)
//   a page of the app (navigation)  "page"       network first, then the last saved app page, so
//                                                the app opens offline and a new deploy shows next open
//   /assets/* (Vite's hashed files) "immutable"  cache first: a file with a given name never changes
//   other files (icons, manifest)   "revalidate" the saved copy now, a fresh one saved for next time

export type CacheRule = "network" | "page" | "immutable" | "revalidate";

/** Bump to drop every cache an older worker made. */
export const CACHE_NAME = "ankr-shell-v1";

/** The cache key the app page is saved under: every app path gets the same `index.html`. */
export const PAGE_KEY = "/";

/** Small unhashed files the installed app needs, saved when the worker installs. */
export const SHELL_FILES: readonly string[] = [
  "/manifest.webmanifest",
  "/icons/icon-192.png",
  "/icons/icon-512.png",
];

/** A query parameter marking the app's own check for a newer deploy (./new-version.ts). */
export const BUILD_CHECK_PARAM = "build-check";

/** Which rule a GET request follows. Anything that is not a GET is always "network". */
export function ruleFor(
  url: URL,
  origin: string,
  method: string,
  mode: string,
): CacheRule {
  if (method !== "GET" || url.origin !== origin) return "network";
  const path = url.pathname;
  if (path === "/api" || path.startsWith("/api/")) return "network";
  if (path === "/gallery" || path.startsWith("/gallery/")) return "network";
  if (path === "/sw.js") return "network";
  // The app asking whether a newer version is deployed (./new-version.ts): always the server's.
  if (url.searchParams.has(BUILD_CHECK_PARAM)) return "network";
  if (mode === "navigate") return "page";
  if (path.startsWith("/assets/")) return "immutable";
  return "revalidate";
}

/** The hashed files an app page loads directly (its script, preloads and styles). */
export function assetsIn(html: string): string[] {
  const found = new Set<string>();
  for (const match of html.matchAll(/(?:src|href)="(\/assets\/[^"]+)"/g)) {
    found.add(match[1]!);
  }
  return [...found];
}
