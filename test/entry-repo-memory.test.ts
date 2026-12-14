// Seam: src/adapters/memory/entry-repo.ts (unit: the in-memory EntryRepo, no database). Runs the
// shared EntryRepo contract (test/entry-repo-contract.ts), so the fake that Worker handler tests
// use behaves like the D1 adapter, cross-user isolation included (ADR 0013).
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { MemoryEntryRepo } from "../src/adapters/memory/entry-repo.ts";
import { entryFor, entryRepoContract } from "./entry-repo-contract.ts";

entryRepoContract("memory", async () => ({
  repo: new MemoryEntryRepo(),
  newUser: async () => randomUUID(),
}));

describe("MemoryEntryRepo", () => {
  it("keeps its own copies, so changing a record after storing it changes nothing", async () => {
    const repo = new MemoryEntryRepo();
    const user = randomUUID();
    const entry = entryFor(user, { note: "kept" });
    await repo.putEntry(user, entry);
    entry.note = "changed";
    const read = await repo.getEntry(user, entry.id);
    read!.note = "changed again";
    expect((await repo.getEntry(user, entry.id))?.note).toBe("kept");
  });
});
