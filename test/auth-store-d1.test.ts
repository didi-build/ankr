// Seam: src/adapters/d1/auth-store.ts and the `users`, `passkeys` and `sessions` tables of
// migrations/0001_initial.sql (integration: a local D1 database from Wrangler, every migration
// applied). The D1 adapter passes the same AuthStore contract as the memory one.
import { afterAll, beforeAll } from "vitest";

import { D1AuthStore } from "../src/adapters/d1/auth-store.ts";
import { authStoreContract } from "./auth-store-contract.ts";
import { openLocalD1, type LocalD1 } from "./d1-local.ts";

let local: LocalD1;

beforeAll(async () => {
  local = await openLocalD1();
}, 60_000);

afterAll(async () => {
  await local?.dispose();
});

// Every test makes its own users, so tests share one database without seeing each other's rows.
authStoreContract("D1", async () => new D1AuthStore(local.db));
