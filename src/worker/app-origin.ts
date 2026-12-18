// The Flutter app's WebAuthn origin (ADR 0029). When an Android app makes or uses a passkey through
// Credential Manager, the passkey's client data names the app, not a website:
// `android:apk-key-hash:<base64url of the SHA-256 of the app's signing certificate>`. The Worker
// accepts that origin next to https://ankr.didi.build, for apps that public/.well-known/assetlinks.json
// lets share Ankr's sign-in (`delegate_permission/common.get_login_creds`).
//
// The fingerprint is the release key's (ADR 0021); test/android-asset-links.test.ts checks it is the
// one in assetlinks.json.

import { toBase64Url } from "./crypto.ts";

/** The release signing key's SHA-256 fingerprint, as assetlinks.json writes it. */
export const APP_KEY_FINGERPRINT =
  "2B:B8:42:F0:BC:3E:2C:FF:83:2E:C9:FC:D9:C2:AF:9A:6D:8A:C8:B5:6E:19:F3:F0:5F:3B:B4:CA:9A:C9:FB:DD";

/** The origin a passkey ceremony from an app signed with `fingerprint` carries. */
export function appOrigin(fingerprint: string): string {
  const bytes = new Uint8Array(
    fingerprint.split(":").map((pair) => parseInt(pair, 16)),
  );
  return `android:apk-key-hash:${toBase64Url(bytes)}`;
}

/** The origin of Ankr's Flutter app (both the test build and the release share the key). */
export const APP_ORIGIN = appOrigin(APP_KEY_FINGERPRINT);
