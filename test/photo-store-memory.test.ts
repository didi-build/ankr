// Seam: src/adapters/memory/photo-store.ts (unit), held to the same contract as the R2 adapter
// (test/photo-store-contract.ts), so handler tests on it hold on R2 too.
import { MemoryPhotoStore } from "../src/adapters/memory/photo-store.ts";
import { photoStoreContract } from "./photo-store-contract.ts";

photoStoreContract("memory", async () => new MemoryPhotoStore());
