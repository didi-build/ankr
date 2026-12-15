// `PhotoStore` in memory, for tests and local runs without R2. Passes the same contract as the R2
// adapter (test/photo-store-contract.ts).

import type { PhotoStore, StoredPhoto } from "../../core/ports.ts";

export class MemoryPhotoStore implements PhotoStore {
  readonly #files = new Map<string, { bytes: Uint8Array; contentType: string }>();

  async put(key: string, bytes: Uint8Array, contentType: string): Promise<void> {
    this.#files.set(key, { bytes: bytes.slice(), contentType });
  }

  async get(key: string): Promise<StoredPhoto | null> {
    const file = this.#files.get(key);
    if (!file) return null;
    const bytes = file.bytes.slice();
    return {
      body: new ReadableStream<Uint8Array>({
        start(controller) {
          controller.enqueue(bytes);
          controller.close();
        },
      }),
      size: bytes.length,
      contentType: file.contentType,
    };
  }

  async delete(key: string): Promise<void> {
    this.#files.delete(key);
  }

  async deleteUnder(prefix: string): Promise<number> {
    let gone = 0;
    for (const key of [...this.#files.keys()]) {
      if (key.startsWith(prefix)) {
        this.#files.delete(key);
        gone++;
      }
    }
    return gone;
  }

  /** The keys stored now, sorted. For tests. */
  keys(): string[] {
    return [...this.#files.keys()].sort();
  }
}
