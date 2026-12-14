// Seam: src/adapters/memory/auth-store.ts (unit: the in-memory AuthStore, no database). Runs the
// shared AuthStore contract (test/auth-store-contract.ts), so the fake that the sign-in handler
// tests use behaves like the D1 adapter.
import { MemoryAuthStore } from "../src/adapters/memory/auth-store.ts";
import { authStoreContract } from "./auth-store-contract.ts";

authStoreContract("memory", async () => new MemoryAuthStore());
