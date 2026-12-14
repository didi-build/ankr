// Seam: the `/api` data routes on D1 with the dev guard, as `wrangler dev` wires them (integration:
// src/worker/api.ts + src/adapters/d1 + src/adapters/d1/dev-user.ts on a local D1 database from
// Wrangler, every migration applied). Proves the dev user's row lets entries be stored (entries
// reference `users`), and that a PUT retry stays one row on the real schema. Handler behaviour in
// detail is in test/worker-api.test.ts (unit, memory adapter).
import { randomUUID } from "node:crypto";
import { afterAll, beforeAll, describe, expect, it } from "vitest";

import { ensureDevUser } from "../src/adapters/d1/dev-user.ts";
import { D1EntryRepo } from "../src/adapters/d1/entry-repo.ts";
import { createApi } from "../src/worker/api.ts";
import { DEV_USER_ID, devGuard } from "../src/worker/auth.ts";
import { openLocalD1, type LocalD1 } from "./d1-local.ts";

let local: LocalD1;

beforeAll(async () => {
  local = await openLocalD1();
}, 60_000);

afterAll(async () => {
  await local?.dispose();
});

const NOW = Date.parse("2026-12-15T01:00:00Z");

describe("the data routes on local D1 with the dev guard", () => {
  it("stores an entry once for the dev user and answers it in its day", async () => {
    const api = createApi({
      repo: new D1EntryRepo(local.db),
      clock: { now: () => NOW },
      auth: devGuard(() => ensureDevUser(local.db, DEV_USER_ID, NOW)),
    });
    const id = randomUUID();
    const put = () =>
      api(
        new Request(`http://localhost:8787/api/entries/${id}`, {
          method: "PUT",
          body: JSON.stringify({
            startedAt: Date.parse("2026-12-14T17:10:00Z"),
            tz: "America/Toronto",
          }),
        }),
      );
    expect((await put()).status).toBe(201);
    expect((await put()).status).toBe(200);

    const day = await (
      await api(new Request("http://localhost:8787/api/days/2026-12-14"))
    ).json();
    expect(day.entries).toHaveLength(1);
    expect(day.entries[0]).toMatchObject({ id, name: "Lunch", gapMs: null });
  });

  it("makes the dev user's row only once", async () => {
    await ensureDevUser(local.db, DEV_USER_ID, NOW);
    await ensureDevUser(local.db, DEV_USER_ID, NOW + 1);
    const row = await local.db
      .prepare("SELECT COUNT(*) AS n FROM users WHERE id = ?")
      .bind(DEV_USER_ID)
      .first<{ n: number }>();
    expect(row?.n).toBe(1);
  });
});
