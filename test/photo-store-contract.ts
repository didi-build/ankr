// The `PhotoStore` contract (src/core/ports.ts), run against each adapter: the memory one
// (test/photo-store-memory.test.ts, unit) and the R2 one on Wrangler's local bucket
// (test/photo-store-r2.test.ts, integration). Write, read, missing, replace, delete.
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { photoKey, userPrefix, type PhotoStore } from "../src/core/ports.ts";
import { fakeJpeg } from "./jpeg-fixture.ts";

const newKey = () => photoKey(randomUUID(), randomUUID(), randomUUID());

async function readAll(stream: ReadableStream<Uint8Array>): Promise<Uint8Array> {
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

export function photoStoreContract(
  name: string,
  open: () => Promise<PhotoStore>,
): void {
  describe(`PhotoStore contract: ${name}`, () => {
    it("reads back what it wrote: bytes, size and content type", async () => {
      const store = await open();
      const key = newKey();
      const bytes = fakeJpeg(800, 600, false);
      await store.put(key, bytes, "image/jpeg");
      const file = await store.get(key);
      expect(file).not.toBeNull();
      expect(file!.contentType).toBe("image/jpeg");
      expect(file!.size).toBe(bytes.length);
      expect([...(await readAll(file!.body))]).toEqual([...bytes]);
    });

    it("answers null for a key with no file", async () => {
      const store = await open();
      expect(await store.get(newKey())).toBeNull();
    });

    it("replaces the file at a key written twice (a retried upload)", async () => {
      const store = await open();
      const key = newKey();
      await store.put(key, fakeJpeg(800, 600), "image/jpeg");
      const second = fakeJpeg(800, 600, false);
      await store.put(key, second, "image/jpeg");
      const file = await store.get(key);
      expect([...(await readAll(file!.body))]).toEqual([...second]);
    });

    it("deletes a file, and deleting a missing key is not an error", async () => {
      const store = await open();
      const key = newKey();
      await store.put(key, fakeJpeg(), "image/jpeg");
      await store.delete(key);
      expect(await store.get(key)).toBeNull();
      await expect(store.delete(newKey())).resolves.toBeUndefined();
    });

    it("deletes every file under a user's prefix, and no one else's", async () => {
      const store = await open();
      const [alice, bob] = [randomUUID(), randomUUID()];
      const aliceKeys = [randomUUID(), randomUUID(), randomUUID()].map((id) =>
        photoKey(alice, randomUUID(), id),
      );
      const bobKey = photoKey(bob, randomUUID(), randomUUID());
      for (const key of [...aliceKeys, bobKey])
        await store.put(key, fakeJpeg(), "image/jpeg");
      expect(await store.deleteUnder(userPrefix(alice))).toBe(3);
      for (const key of aliceKeys) expect(await store.get(key)).toBeNull();
      expect(await store.get(bobKey)).not.toBeNull();
      expect(await store.deleteUnder(userPrefix(alice))).toBe(0);
    });

    it("keeps files under different keys apart", async () => {
      const store = await open();
      const [a, b] = [newKey(), newKey()];
      await store.put(a, fakeJpeg(100, 100), "image/jpeg");
      expect(await store.get(b)).toBeNull();
    });
  });
}
