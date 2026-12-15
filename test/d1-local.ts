// A throwaway local D1 database (and R2 bucket) for integration tests: Wrangler's
// `getPlatformProxy` gives the same `DB` and `BUCKET` bindings `wrangler dev` uses (Miniflare's D1
// and R2, in memory with `persist: false`), and every `migrations/*.sql` file is applied in name
// order, as `wrangler d1 migrations apply` and Foreman do. Nothing leaves the machine.
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { getPlatformProxy } from "wrangler";

import type { D1Database } from "../src/adapters/d1/d1.ts";
import type { R2Bucket } from "../src/adapters/r2/r2.ts";

const ROOT = fileURLToPath(new URL("..", import.meta.url));
export const MIGRATIONS_DIR = join(ROOT, "migrations");

export interface LocalD1 {
  db: D1Database;
  /** The local `BUCKET` from the same proxy, empty at the start. */
  bucket: R2Bucket;
  dispose(): Promise<void>;
}

/** Splits a migration into statements. Ours hold no `;` inside strings, and comments are dropped. */
export function migrationStatements(sql: string): string[] {
  return sql
    .split("\n")
    .filter((line) => !line.trimStart().startsWith("--"))
    .join("\n")
    .split(";")
    .map((statement) => statement.trim())
    .filter(Boolean);
}

export async function openLocalD1(): Promise<LocalD1> {
  // Local only: no metrics, and no fetch of Cloudflare's request.cf data (as in CI's preview-check).
  process.env.WRANGLER_SEND_METRICS = "false";
  process.env.CLOUDFLARE_CF_FETCH_ENABLED = "false";
  const proxy = await getPlatformProxy<{ DB: D1Database; BUCKET: R2Bucket }>({
    configPath: join(ROOT, "wrangler.jsonc"),
    persist: false,
  });
  const db = proxy.env.DB;
  const files = readdirSync(MIGRATIONS_DIR)
    .filter((name) => name.endsWith(".sql"))
    .sort();
  for (const file of files) {
    const statements = migrationStatements(
      readFileSync(join(MIGRATIONS_DIR, file), "utf8"),
    );
    await db.batch(statements.map((statement) => db.prepare(statement)));
  }
  return { db, bucket: proxy.env.BUCKET, dispose: () => proxy.dispose() };
}
