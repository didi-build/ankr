// `PhotoStore` on the private R2 bucket bound as `BUCKET` (ADR 0009). The bucket has no public
// access; the Worker is the only reader, after its sign-in and ownership checks. Nothing here logs
// keys or bytes (keys hold user and entry ids).

import type { PhotoStore, StoredPhoto } from "../../core/ports.ts";
import type { R2Bucket } from "./r2.ts";

/** Used when an object was stored without a content type (not done by this adapter). */
const FALLBACK_CONTENT_TYPE = "application/octet-stream";

export class R2PhotoStore implements PhotoStore {
  readonly #bucket: R2Bucket;

  constructor(bucket: R2Bucket) {
    this.#bucket = bucket;
  }

  async put(key: string, bytes: Uint8Array, contentType: string): Promise<void> {
    await this.#bucket.put(key, bytes, { httpMetadata: { contentType } });
  }

  async get(key: string): Promise<StoredPhoto | null> {
    const object = await this.#bucket.get(key);
    if (!object) return null;
    return {
      body: object.body,
      size: object.size,
      contentType: object.httpMetadata?.contentType ?? FALLBACK_CONTENT_TYPE,
    };
  }

  async delete(key: string): Promise<void> {
    await this.#bucket.delete(key);
  }

  async deleteUnder(prefix: string): Promise<number> {
    // R2 lists at most 1,000 keys a page and deletes up to 1,000 at once. Each page is deleted,
    // then the prefix is listed again from the start, so no cursor outlives the keys it pointed at.
    let gone = 0;
    for (;;) {
      const page = await this.#bucket.list({ prefix, limit: 1000 });
      const keys = page.objects.map((o) => o.key);
      if (keys.length === 0) break;
      await this.#bucket.delete(keys);
      gone += keys.length;
    }
    return gone;
  }
}
