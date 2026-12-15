// The service worker (ADR 0014), built to /sw.js (vite.config.ts) and registered by ./main.tsx in
// production builds. It makes the app open with no network and lets Chrome offer to install Ankr:
// Chrome shows its install prompt only for a site whose service worker answers fetches.
//
// The rules for each request are in ./sw-cache.ts. On install it saves the current app page, the
// hashed files that page loads, and the icons and manifest. Each online open saves the newest page
// and drops hashed files that page no longer uses, so old versions don't pile up.
//
// Types: the project compiles against the DOM library, which has no service worker types, so the
// few this file uses are declared below.

import { CACHE_NAME, PAGE_KEY, SHELL_FILES, assetsIn, ruleFor } from "./sw-cache.ts";

interface ExtendableEvent extends Event {
  waitUntil(promise: Promise<unknown>): void;
}
interface FetchEvent extends ExtendableEvent {
  readonly request: Request;
  respondWith(response: Promise<Response>): void;
}
interface ServiceWorkerScope {
  readonly location: Location;
  readonly clients: { claim(): Promise<void> };
  skipWaiting(): Promise<void>;
  addEventListener(
    type: "install" | "activate",
    listener: (event: ExtendableEvent) => void,
  ): void;
  addEventListener(type: "fetch", listener: (event: FetchEvent) => void): void;
}

const sw = self as unknown as ServiceWorkerScope;

/** Saves an app page and the hashed files it loads; drops hashed files it no longer loads. */
async function savePage(cache: Cache, page: Response): Promise<void> {
  const html = await page.clone().text();
  const assets = assetsIn(html);
  await cache.put(PAGE_KEY, page);
  await Promise.all(
    assets.map(async (path) => {
      if (!(await cache.match(path))) await cache.add(path);
    }),
  );
  const keep = new Set(assets);
  for (const request of await cache.keys()) {
    const path = new URL(request.url).pathname;
    if (path.startsWith("/assets/") && !keep.has(path)) await cache.delete(request);
  }
}

/** A page response that may stand in for any app path. */
function usablePage(response: Response): boolean {
  return response.ok && !response.redirected && response.type === "basic";
}

async function page(request: Request): Promise<Response> {
  const cache = await caches.open(CACHE_NAME);
  try {
    const response = await fetch(request);
    if (usablePage(response)) {
      // Saving can finish after the page is shown; a failed save only means an older copy stays.
      savePage(cache, response.clone()).catch(() => undefined);
    }
    return response;
  } catch (error) {
    const saved = await cache.match(PAGE_KEY);
    if (saved) return saved;
    throw error;
  }
}

async function immutable(request: Request): Promise<Response> {
  const cache = await caches.open(CACHE_NAME);
  const saved = await cache.match(request);
  if (saved) return saved;
  const response = await fetch(request);
  if (response.ok) await cache.put(request, response.clone());
  return response;
}

async function revalidate(request: Request): Promise<Response> {
  const cache = await caches.open(CACHE_NAME);
  const saved = await cache.match(request);
  const fresh = fetch(request).then(async (response) => {
    if (response.ok) await cache.put(request, response.clone());
    return response;
  });
  if (saved) {
    fresh.catch(() => undefined);
    return saved;
  }
  return fresh;
}

sw.addEventListener("install", (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE_NAME);
      await cache.addAll([...SHELL_FILES]);
      const response = await fetch(PAGE_KEY);
      if (usablePage(response)) await savePage(cache, response);
      await sw.skipWaiting();
    })(),
  );
});

sw.addEventListener("activate", (event) => {
  event.waitUntil(
    (async () => {
      for (const name of await caches.keys()) {
        if (name !== CACHE_NAME) await caches.delete(name);
      }
      await sw.clients.claim();
    })(),
  );
});

sw.addEventListener("fetch", (event) => {
  const { request } = event;
  const rule = ruleFor(
    new URL(request.url),
    sw.location.origin,
    request.method,
    request.mode,
  );
  if (rule === "network") return;
  if (rule === "page") event.respondWith(page(request));
  else if (rule === "immutable") event.respondWith(immutable(request));
  else event.respondWith(revalidate(request));
});
