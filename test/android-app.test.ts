// Seam: which Android row Settings shows, and how a tab learns it runs inside the Android app
// (unit: src/app/android-app.ts with a fake storage; no browser or phone). Also keeps the app's
// version in step across src/app/android-app.ts, android/twa-manifest.json and
// android/app/build.gradle, since the page compares the version the app sends with the newest one.
// Installing and opening the real app is the manual phone check (docs/runbooks/android-app.md).
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

import {
  ANDROID_DEV_LOG_URL,
  ANDROID_PERMS_KEY,
  ANDROID_TEST_NUDGE_URL,
  TEST_NUDGE_FROM_VERSION,
  channelAllowed,
  storedAndroidPerms,
  ANDROID_APK_URL,
  ANDROID_OPEN_URL,
  ANDROID_VERSION_KEY,
  LATEST_ANDROID_VERSION_CODE,
  ANDROID_TOAST_QUIET_MS,
  androidAppRow,
  offerAndroidToast,
  isAndroidBrowser,
  noteAndroidLaunch,
  storedAndroidVersion,
} from "../src/app/android-app.ts";

const root = fileURLToPath(new URL("..", import.meta.url));
const read = (path: string) => readFileSync(join(root, path), "utf8");

const fakeStorage = () => {
  const items = new Map<string, string>();
  return {
    getItem: (k: string) => items.get(k) ?? null,
    setItem: (k: string, v: string) => void items.set(k, v),
  };
};

describe("androidAppRow", () => {
  const latest = LATEST_ANDROID_VERSION_CODE;

  it("offers the APK in Chrome on Android when the app is not installed", () => {
    expect(
      androidAppRow({ onAndroid: true, appVersion: undefined, appInstalled: false }),
    ).toEqual({ kind: "get", href: ANDROID_APK_URL });
  });

  it("offers to open the installed app from Chrome on Android", () => {
    expect(
      androidAppRow({ onAndroid: true, appVersion: undefined, appInstalled: true }),
    ).toEqual({
      kind: "open",
      href: ANDROID_OPEN_URL,
    });
  });

  it("offers the new APK inside an older app, and the version and Developer log inside the newest", () => {
    expect(
      androidAppRow({ onAndroid: true, appVersion: latest - 1, appInstalled: false }),
    ).toEqual({ kind: "update", href: ANDROID_APK_URL });
    expect(
      androidAppRow({ onAndroid: true, appVersion: latest, appInstalled: false }),
    ).toEqual({
      kind: "current",
      version: latest,
      devLogHref: ANDROID_DEV_LOG_URL,
      ...(latest >= TEST_NUDGE_FROM_VERSION
        ? { testNudgeHref: ANDROID_TEST_NUDGE_URL }
        : {}),
    });
  });

  it("offers Test nudge only from the app version that answers it", () => {
    expect(
      androidAppRow({
        onAndroid: true,
        appVersion: Math.max(latest, TEST_NUDGE_FROM_VERSION),
        appInstalled: false,
      }),
    ).toMatchObject({ kind: "current", testNudgeHref: ANDROID_TEST_NUDGE_URL });
  });

  it("shows nothing on an iPhone or a computer", () => {
    expect(
      androidAppRow({ onAndroid: false, appVersion: undefined, appInstalled: false }),
    ).toEqual({ kind: "none" });
  });
});

describe("noteAndroidLaunch", () => {
  it("remembers ?android=<versionCode> and returns the address without it", () => {
    const storage = fakeStorage();
    const tidy = noteAndroidLaunch(
      "https://ankr.didi.build/add?android=2&x=1#top",
      "",
      storage,
    );
    expect(tidy).toBe("/add?x=1#top");
    expect(storedAndroidVersion(storage)).toBe(2);
  });

  it("treats the app's referrer as the first app version when no version came", () => {
    const storage = fakeStorage();
    expect(
      noteAndroidLaunch(
        "https://ankr.didi.build/",
        "android-app://build.didi.ankr/",
        storage,
      ),
    ).toBeUndefined();
    expect(storage.getItem(ANDROID_VERSION_KEY)).toBe("1");
  });

  it("leaves a plain Chrome tab unmarked", () => {
    const storage = fakeStorage();
    expect(
      noteAndroidLaunch("https://ankr.didi.build/?android=abc", "", storage),
    ).toBeUndefined();
    expect(storedAndroidVersion(storage)).toBeUndefined();
  });
});

describe("isAndroidBrowser", () => {
  it("reads Android from the user agent", () => {
    expect(
      isAndroidBrowser("Mozilla/5.0 (Linux; Android 15; Pixel 8) Chrome/131"),
    ).toBe(true);
    expect(
      isAndroidBrowser("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)"),
    ).toBe(false);
  });
});

describe("the Android app's version and launch URLs", () => {
  const twa = JSON.parse(read("android/twa-manifest.json")) as {
    appVersionCode: number;
    startUrl: string;
    shortcuts: { url: string }[];
  };
  const gradle = read("android/app/build.gradle");
  const v = LATEST_ANDROID_VERSION_CODE;

  it("is the same in the page, twa-manifest.json and build.gradle", () => {
    expect(twa.appVersionCode).toBe(v);
    expect(gradle).toMatch(new RegExp(`\\bversionCode ${v}\\b`));
  });

  it("sends ?android=<versionCode> on launch and from the Log food shortcut", () => {
    expect(twa.startUrl).toBe(`/?android=${v}`);
    expect(gradle).toContain(`launchUrl: '/?android=${v}'`);
    expect(twa.shortcuts.map((s) => s.url)).toEqual([
      `https://ankr.didi.build/add?android=${v}`,
    ]);
    expect(gradle).toContain(`url:'https://ankr.didi.build/add?android=${v}'`);
  });

  it("lists the app in the web manifest so Chrome can tell it is installed", () => {
    const manifest = JSON.parse(read("public/manifest.webmanifest")) as {
      related_applications: { platform: string; id: string }[];
      prefer_related_applications: boolean;
    };
    expect(manifest.related_applications).toEqual([
      { platform: "play", id: "build.didi.ankr" },
    ]);
    expect(manifest.prefer_related_applications).toBe(false);
  });
});

describe("offerAndroidToast (landing page)", () => {
  const get = { kind: "get", href: ANDROID_APK_URL } as const;
  const now = Date.UTC(2026, 11, 16);

  it("offers the app where Settings would say Get, until Not now", () => {
    expect(offerAndroidToast(get, undefined, now)).toBe(true);
    expect(offerAndroidToast(get, now - 1000, now)).toBe(false);
  });

  it("offers it again 30 days after Not now", () => {
    expect(offerAndroidToast(get, now - ANDROID_TOAST_QUIET_MS, now)).toBe(true);
  });

  it("never offers it when the app is installed, inside the app, or off Android", () => {
    expect(
      offerAndroidToast({ kind: "open", href: ANDROID_OPEN_URL }, undefined, now),
    ).toBe(false);
    expect(
      offerAndroidToast({ kind: "update", href: ANDROID_APK_URL }, undefined, now),
    ).toBe(false);
    expect(offerAndroidToast({ kind: "none" }, undefined, now)).toBe(false);
  });
});

describe("the app's permissions (ADR 0027)", () => {
  it("remembers the list the app sends and tidies it from the address", () => {
    const storage = fakeStorage();
    const tidy = noteAndroidLaunch(
      "https://ankr.didi.build/settings?android=19&perms=notifications,overlay",
      "",
      storage,
    );
    expect(tidy).toBe("/settings");
    expect([...storedAndroidPerms(storage)!]).toEqual(["notifications", "overlay"]);
    expect(storage.getItem(ANDROID_PERMS_KEY)).toBe("notifications,overlay");
  });

  it("knows nothing when the app never sent a list, and an empty list means none granted", () => {
    expect(storedAndroidPerms(fakeStorage())).toBeUndefined();
    const storage = fakeStorage();
    noteAndroidLaunch("https://ankr.didi.build/?android=19&perms=", "", storage);
    expect(storedAndroidPerms(storage)!.size).toBe(0);
  });

  it("needs both the banner and the full screen for alarms", () => {
    const some = new Set(["notifications", "overlay"] as const);
    expect(channelAllowed(some, "notifications")).toBe(true);
    expect(channelAllowed(some, "alarms")).toBe(false);
    expect(channelAllowed(new Set(["overlay", "fullscreen"] as const), "alarms")).toBe(
      true,
    );
  });
});
