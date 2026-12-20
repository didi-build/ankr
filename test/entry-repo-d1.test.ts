// Seam: src/adapters/d1/entry-repo.ts and migrations/*.sql (integration: a local D1 database from
// Wrangler, with every migration applied). Proves the migrations apply, the schema holds the seven
// v1 tables, and the D1 adapter passes the same EntryRepo contract as the memory adapter
// (test/entry-repo-contract.ts), cross-user isolation included (ADR 0013).
import { randomUUID } from "node:crypto";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

import { D1EntryRepo } from "../src/adapters/d1/entry-repo.ts";
import type { D1Database } from "../src/adapters/d1/d1.ts";
import { entryFor, entryRepoContract, photoFor } from "./entry-repo-contract.ts";
import { openLocalD1, type LocalD1 } from "./d1-local.ts";

let local: LocalD1;

beforeAll(async () => {
  local = await openLocalD1();
}, 60_000);

afterAll(async () => {
  await local?.dispose();
});

/** Adds a `users` row, which entries, days and settings reference. */
async function insertUser(db: D1Database): Promise<string> {
  const id = randomUUID();
  await db
    .prepare(
      "INSERT INTO users (id, google_sub, email, created_at) VALUES (?, ?, ?, ?)",
    )
    .bind(id, `sub-${id}`, `${id}@example.test`, Date.now())
    .run();
  return id;
}

// Every test makes its own users, so tests share one database without seeing each other's rows.
entryRepoContract("D1", async () => ({
  repo: new D1EntryRepo(local.db),
  newUser: () => insertUser(local.db),
}));

describe("migrations (integration: local D1)", () => {
  it("create exactly the seven v1 tables, the nudge settings (ADR 0027) and routines (ADR 0031)", async () => {
    const { results } = await local.db
      .prepare(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_cf_%' AND name != 'd1_migrations' ORDER BY name",
      )
      .all<{ name: string }>();
    expect(results.map((r) => r.name)).toEqual([
      "alert_settings",
      "days",
      "entries",
      "passkeys",
      "photos",
      "routine_runs",
      "routine_settings",
      "sessions",
      "settings",
      "users",
    ]);
  });

  it("default the day cutoff to 5 AM (300 minutes)", async () => {
    const user = await insertUser(local.db);
    await local.db
      .prepare("INSERT INTO settings (user_id, tz) VALUES (?, ?)")
      .bind(user, "America/Toronto")
      .run();
    const repo = new D1EntryRepo(local.db);
    expect((await repo.getSettings(user))?.dayCutoffMinutes).toBe(300);
  });

  it("refuse a closed day that is neither bed nor auto", async () => {
    const user = await insertUser(local.db);
    await expect(
      local.db
        .prepare(
          "INSERT INTO days (user_id, day, closed_at, closed_by) VALUES (?, ?, ?, ?)",
        )
        .bind(user, "2026-12-14", 0, "nap")
        .run(),
    ).rejects.toThrow(/CHECK/);
  });

  it("refuse an entry for a user who doesn't exist", async () => {
    const repo = new D1EntryRepo(local.db);
    const ghost = randomUUID();
    await expect(repo.putEntry(ghost, entryFor(ghost))).rejects.toThrow(/FOREIGN KEY/);
  });

  it("remove all of a user's rows when the user is deleted, and leave other users alone", async () => {
    const repo = new D1EntryRepo(local.db);
    const [gone, kept] = [await insertUser(local.db), await insertUser(local.db)];
    for (const user of [gone, kept]) {
      const entry = entryFor(user);
      await repo.putEntry(user, entry);
      await repo.putPhoto(user, photoFor(user, entry.id));
      await repo.closeDay(user, {
        userId: user,
        day: entry.day,
        closedAt: 0,
        closedBy: "bed",
      });
      await repo.putSettings(user, { userId: user, tz: "UTC", dayCutoffMinutes: 300 });
      await local.db
        .prepare(
          "INSERT INTO sessions (id_hash, user_id, expires_at, created_at) VALUES (?, ?, 0, 0)",
        )
        .bind(randomUUID(), user)
        .run();
      await local.db
        .prepare(
          "INSERT INTO passkeys (credential_id, user_id, public_key, created_at) VALUES (?, ?, 'pk', 0)",
        )
        .bind(randomUUID(), user)
        .run();
    }

    await local.db.prepare("DELETE FROM users WHERE id = ?").bind(gone).run();

    const count = async (user: string) => {
      const row = await local.db
        .prepare(
          `SELECT
             (SELECT COUNT(*) FROM entries WHERE user_id = ?1)
           + (SELECT COUNT(*) FROM photos WHERE entry_id IN (SELECT id FROM entries WHERE user_id = ?1))
           + (SELECT COUNT(*) FROM days WHERE user_id = ?1)
           + (SELECT COUNT(*) FROM settings WHERE user_id = ?1)
           + (SELECT COUNT(*) FROM sessions WHERE user_id = ?1)
           + (SELECT COUNT(*) FROM passkeys WHERE user_id = ?1) AS n`,
        )
        .bind(user)
        .first<{ n: number }>();
      return row?.n;
    };
    expect(await count(gone)).toBe(0);
    expect(await count(kept)).toBe(6);
    // Photos are counted through their entries; check the cascade reached them directly too.
    const orphans = await local.db
      .prepare(
        "SELECT COUNT(*) AS n FROM photos WHERE entry_id NOT IN (SELECT id FROM entries)",
      )
      .first<{ n: number }>();
    expect(orphans?.n).toBe(0);
  });
});
