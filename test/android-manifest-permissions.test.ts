// Unit seam: the Flutter app's AndroidManifest.xml declares every permission the native alarm code
// uses. A missing one only shows on a phone, as a crash: VIBRATE was missing and the ringing
// service (RingService.java) crashed in a loop on the first gym alarm (ADR 0031).

import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const manifest = readFileSync("app/android/app/src/main/AndroidManifest.xml", "utf8");
const declared = [
  ...manifest.matchAll(/<uses-permission\s+android:name="android\.permission\.(\w+)"/g),
].map((m) => m[1]);

describe("Android app permissions", () => {
  it.each([
    ["VIBRATE", "the alarms vibrate while they ring"],
    ["POST_NOTIFICATIONS", "nudges and alarms notify"],
    ["USE_EXACT_ALARM", "alarms ring on time"],
    ["USE_FULL_SCREEN_INTENT", "alarm screens over the lock screen"],
    ["SYSTEM_ALERT_WINDOW", "banners and the checklist float over other apps"],
    ["FOREGROUND_SERVICE", "the ringing service"],
    ["FOREGROUND_SERVICE_SYSTEM_EXEMPTED", "the ringing service's type"],
    ["RECEIVE_BOOT_COMPLETED", "alarms come back after a reboot"],
  ])("declares %s (%s)", (permission) => {
    expect(declared).toContain(permission);
  });
});
