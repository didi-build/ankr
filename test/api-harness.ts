// The harness for unit tests of the `/api` data routes (src/worker/api.ts): `createApi` on the
// in-memory EntryRepo and PhotoStore, a fixed Clock and a stub Authenticator that signs in whoever
// the `x-test-user` header names. Used by test/worker-api.test.ts and
// test/worker-api-photos.test.ts.
import { randomUUID } from "node:crypto";

import { MemoryEntryRepo } from "../src/adapters/memory/entry-repo.ts";
import { MemoryPhotoStore } from "../src/adapters/memory/photo-store.ts";
import type { EntryRepo } from "../src/core/ports.ts";
import { createApi } from "../src/worker/api.ts";
import type { Authenticator } from "../src/worker/auth.ts";

export const TZ = "America/Toronto"; // UTC-5 in December
/** 2026-12-14 20:00 in Toronto. */
export const NOW = Date.parse("2026-12-15T01:00:00Z");
export const at = (iso: string) => Date.parse(iso);
/** 2026-12-15 6:00 AM in Toronto, the next morning. */
export const LATER = Date.parse("2026-12-15T11:00:00Z");

export const ALICE = randomUUID();
export const BOB = randomUUID();

/** Signs in whoever the test names in the `x-test-user` header; no header is nobody. */
const headerAuth: Authenticator = {
  userIdFor: async (request) => request.headers.get("x-test-user"),
};

export interface CallOptions {
  /** Who is signed in: ALICE by default, null for nobody. */
  user?: string | null;
  /** A JSON body (an object, or a string sent as it is). */
  body?: unknown;
  /** A raw body, sent with `contentType`. */
  bytes?: Uint8Array<ArrayBuffer>;
  contentType?: string;
}

export function setup(
  repo: EntryRepo = new MemoryEntryRepo(),
  now = NOW,
  photos = new MemoryPhotoStore(),
) {
  const api = createApi({ repo, photos, clock: { now: () => now }, auth: headerAuth });
  const call = (method: string, path: string, options: CallOptions = {}) => {
    const headers: Record<string, string> = {};
    const user = options.user === undefined ? ALICE : options.user;
    if (user) headers["x-test-user"] = user;
    let body: BodyInit | undefined;
    if (options.bytes !== undefined) {
      headers["content-type"] = options.contentType ?? "image/jpeg";
      body = options.bytes;
    } else if (options.body !== undefined) {
      headers["content-type"] = "application/json";
      body =
        typeof options.body === "string" ? options.body : JSON.stringify(options.body);
    }
    return api(
      new Request(`https://ankr.didi.build${path}`, { method, headers, body }),
    );
  };
  const putEntry = (id: string, body: unknown, user?: string | null) =>
    call("PUT", `/api/entries/${id}`, { body, user });
  return { repo, photos, call, putEntry };
}
