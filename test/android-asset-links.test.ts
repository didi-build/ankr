// Seam: the Android app's trust link (unit: reads public/.well-known/assetlinks.json and
// android/twa-manifest.json from the repo, no phone or network). Chrome opens Ankr full screen in
// the Android app only when the site's Digital Asset Links file names the app's package and the
// SHA-256 fingerprint of its signing key, and the app names the same site (ADR 0021). The two files
// are edited by hand, so this proves they agree. Whether Chrome accepts them is the manual phone
// check in docs/runbooks/android-app.md. It also checks git tracks the app's Java classes.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { alertsView, DEFAULT_ALERTS } from "../src/core/alerts.ts";
import { APP_KEY_FINGERPRINT } from "../src/worker/app-origin.ts";
import {
  ANDROID_DEV_LOG_URL,
  ANDROID_TEST_NUDGE_URL,
  androidPermissionUrl,
} from "../src/app/android-app.ts";

const root = fileURLToPath(new URL("..", import.meta.url));

interface AssetStatement {
  relation: string[];
  target: {
    namespace: string;
    package_name: string;
    sha256_cert_fingerprints: string[];
  };
}
interface TwaManifest {
  packageId: string;
  host: string;
  startUrl: string;
  fullScopeUrl: string;
  fingerprints: { name: string; value: string }[];
  shortcuts: { name: string; url: string }[];
}

const readJson = <T>(path: string): T =>
  JSON.parse(readFileSync(join(root, path), "utf8")) as T;
const assetLinks = readJson<AssetStatement[]>("public/.well-known/assetlinks.json");
const twa = readJson<TwaManifest>("android/twa-manifest.json");

describe("Android app trust link (assetlinks.json)", () => {
  it("lets exactly one app, build.didi.ankr, open the site full screen", () => {
    expect(assetLinks).toHaveLength(2);
    const [statement] = assetLinks;
    expect(statement.relation).toEqual([
      "delegate_permission/common.handle_all_urls",
      // Lets the app post to the page as the site itself (nudge lists, ADR 0022).
      "delegate_permission/common.use_as_origin",
      // Lets the Flutter app use Ankr's passkeys and sign-in (ADR 0029).
      "delegate_permission/common.get_login_creds",
    ]);
    expect(statement.target.namespace).toBe("android_app");
    expect(statement.target.package_name).toBe("build.didi.ankr");
    expect(statement.target.package_name).toBe(twa.packageId);
  });

  it("lets the Flutter test build share sign-in only, never open links (ADR 0029)", () => {
    const next = assetLinks[1];
    expect(next.relation).toEqual(["delegate_permission/common.get_login_creds"]);
    expect(next.target.package_name).toBe("build.didi.ankr.next");
    expect(next.target.sha256_cert_fingerprints).toEqual(
      assetLinks[0].target.sha256_cert_fingerprints,
    );
  });

  it("names the key the Worker accepts passkeys from the app for", () => {
    expect(assetLinks[0].target.sha256_cert_fingerprints).toContain(
      APP_KEY_FINGERPRINT,
    );
  });

  it("names the same signing-key fingerprints as the Android project", () => {
    const fingerprints = assetLinks[0].target.sha256_cert_fingerprints;
    expect(fingerprints.length).toBeGreaterThan(0);
    for (const value of fingerprints) {
      expect(value).toMatch(/^([0-9A-F]{2}:){31}[0-9A-F]{2}$/);
    }
    expect([...fingerprints].sort()).toEqual(
      twa.fingerprints.map((f) => f.value).sort(),
    );
  });

  it("is served from the site's public folder, outside the Worker's /api routes", () => {
    expect(existsSync(join(root, "public/.well-known/assetlinks.json"))).toBe(true);
  });
});

describe("Android app (android/twa-manifest.json)", () => {
  it("opens the permanent address and lands on Today", () => {
    expect(twa.host).toBe("ankr.didi.build");
    expect(twa.fullScopeUrl).toBe("https://ankr.didi.build/");
    expect(new URL(twa.startUrl, twa.fullScopeUrl).pathname).toBe("/");
  });

  it("keeps the long-press Log food shortcut on Add, like the installed web app", () => {
    expect(twa.shortcuts.map((s) => [s.name, new URL(s.url).pathname])).toEqual([
      ["Log food", "/add"],
    ]);
  });
});

describe("Android app sources", () => {
  it("keeps the app's Java classes in git (the package folder is named build/)", () => {
    const tracked = execFileSync("git", ["ls-files", "android/app/src/main/java"], {
      cwd: root,
      encoding: "utf8",
    });
    for (const name of [
      "LauncherActivity",
      "Application",
      "DelegationService",
      "PageLink",
      "NudgeFetch",
      "NudgeAlarms",
      "NudgeReceiver",
      "RearmReceiver",
      "AlarmActivity",
      "Alerts",
      "BannerOverlay",
      "PermissionActivity",
      "AlarmSound",
    ]) {
      expect(tracked).toContain(
        `android/app/src/main/java/build/didi/ankr/${name}.java`,
      );
    }
  });
});

describe("Android app nudge list (ADR 0022, ADR 0025)", () => {
  const java = (name: string) =>
    readFileSync(
      join(root, `android/app/src/main/java/build/didi/ankr/${name}.java`),
      "utf8",
    );

  it("fetches the list from the server with its own key (ADR 0025)", () => {
    const fetch = java("NudgeFetch");
    expect(fetch).toContain('"/api/nudges?tz="');
    expect(fetch).toContain('"Bearer " + store.key()');
  });

  it("reads version 1 of the ankr.nudges message", () => {
    const list = java("NudgeList");
    expect(list).toContain('TYPE = "ankr.nudges"');
    expect(list).toContain("VERSION = 1");
  });

  it("knows the three buttons the web rules hand over", () => {
    const nudge = java("Nudge");
    for (const action of ["log", "snooze", "bed"])
      expect(nudge).toContain(`"${action}"`);
  });

  it("reads every alerts field the server sends (ADR 0027, 0028)", () => {
    // The contract between src/core/alerts.ts and Alerts.java: a renamed field would silently
    // fall back to its default on the phone.
    const alerts = java("Alerts");
    const view = alertsView(DEFAULT_ALERTS);
    for (const key of ["nudgesOn", "snoozeMinutes", "notifications", "alarms"]) {
      expect(view).toHaveProperty(key);
      expect(alerts).toContain(`"${key}"`);
    }
    for (const key of Object.keys(view.notifications))
      expect(alerts).toContain(`n.optBoolean("${key}"`);
    for (const key of Object.keys(view.alarms))
      expect(alerts).toContain(`a.optBoolean("${key}"`);
  });

  it("reads today's log times for the banner's knots", () => {
    expect(java("NudgeList")).toContain('o.optJSONArray("logs")');
  });

  it("answers every ankr:// link the page opens", () => {
    const manifest = readFileSync(
      join(root, "android/app/src/main/AndroidManifest.xml"),
      "utf8",
    );
    const urls = [
      ANDROID_TEST_NUDGE_URL,
      ANDROID_DEV_LOG_URL,
      androidPermissionUrl("notifications"),
      androidPermissionUrl("alarms"),
    ];
    for (const url of urls) {
      const host = /^intent:\/\/([^/#]+)/.exec(url)?.[1];
      expect(host, url).toBeTruthy();
      expect(manifest).toContain(
        `<data android:scheme="ankr" android:host="${host}" />`,
      );
    }
    const permission = java("PermissionActivity");
    for (const what of ["notifications", "alarms"])
      expect(permission).toContain(`"${what}".equals(what)`);
  });
});
