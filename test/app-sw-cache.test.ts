// Seam: the service worker's caching rules in src/app/sw-cache.ts (unit: pure functions, no
// browser). Proves which requests the worker leaves to the network (the API, sign-in, the gallery,
// other sites, anything but GET), which it treats as the app page, which hashed files it keeps for
// good, and which hashed files an app page loads. How the worker uses the Cache API is checked by
// hand in a browser (docs/runbooks/install-on-phone.md).
import { describe, expect, it } from "vitest";

import { assetsIn, ruleFor } from "../src/app/sw-cache.ts";

const ORIGIN = "https://ankr.didi.build";
const rule = (path: string, mode = "no-cors", method = "GET", origin = ORIGIN) =>
  ruleFor(new URL(path, origin), ORIGIN, method, mode);

describe("ruleFor", () => {
  it("never touches the API, sign-in redirects included", () => {
    expect(rule("/api/days/2026-12-14", "cors")).toBe("network");
    expect(rule("/api/auth/google/callback?code=x", "navigate")).toBe("network");
    expect(rule("/api", "navigate")).toBe("network");
  });

  it("leaves writes, other sites, the gallery and the worker itself alone", () => {
    expect(rule("/api/entries/x", "cors", "PUT")).toBe("network");
    expect(rule("/", "navigate", "POST")).toBe("network");
    expect(rule("/photo.png", "no-cors", "GET", "https://example.com")).toBe("network");
    expect(rule("/gallery/", "navigate")).toBe("network");
    expect(rule("/gallery", "navigate")).toBe("network");
    expect(rule("/sw.js")).toBe("network");
  });

  it("always asks the server when the app checks for a newer deploy", () => {
    expect(rule("/?build-check=1", "cors")).toBe("network");
    expect(rule("/?build-check=1", "navigate")).toBe("network");
  });

  it("treats every app page as the one app page", () => {
    for (const path of ["/", "/add", "/days", "/settings", "/signin/"]) {
      expect(rule(path, "navigate")).toBe("page");
    }
  });

  it("keeps hashed files for good and revalidates the rest", () => {
    expect(rule("/assets/index-hiyRp6QO.js", "cors")).toBe("immutable");
    expect(rule("/assets/hanken-grotesk-latin-800-normal-KQ5tvtTT.woff2", "cors")).toBe(
      "immutable",
    );
    expect(rule("/manifest.webmanifest", "cors")).toBe("revalidate");
    expect(rule("/icons/icon-192.png")).toBe("revalidate");
  });
});

describe("assetsIn", () => {
  it("lists the hashed files a built page loads, once each", () => {
    const html = `<script type="module" crossorigin src="/assets/index-a1.js"></script>
      <link rel="modulepreload" crossorigin href="/assets/Today-b2.js">
      <link rel="stylesheet" crossorigin href="/assets/Today-c3.css">
      <link rel="stylesheet" href="/assets/Today-c3.css">
      <link rel="manifest" href="/manifest.webmanifest" />`;
    expect(assetsIn(html)).toEqual([
      "/assets/index-a1.js",
      "/assets/Today-b2.js",
      "/assets/Today-c3.css",
    ]);
  });
});
