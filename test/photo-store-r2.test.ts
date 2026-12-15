// Seam: src/adapters/r2/photo-store.ts (integration: Wrangler's local R2 bucket, the same `BUCKET`
// binding `wrangler dev` uses, in memory). Write, read and missing on a real R2 API, through the
// PhotoStore contract (test/photo-store-contract.ts).
import { afterAll, beforeAll } from "vitest";

import { R2PhotoStore } from "../src/adapters/r2/photo-store.ts";
import { openLocalD1, type LocalD1 } from "./d1-local.ts";
import { photoStoreContract } from "./photo-store-contract.ts";

let local: LocalD1;

beforeAll(async () => {
  local = await openLocalD1();
}, 60_000);

afterAll(async () => {
  await local?.dispose();
});

photoStoreContract("R2 (local binding)", async () => new R2PhotoStore(local.bucket));
