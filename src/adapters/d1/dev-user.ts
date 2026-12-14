// The dev guard's user row on D1 (src/worker/auth.ts). Entries reference `users (id)`, so local
// runs with the dev guard need the row before the first entry. Local only; deleted with the dev
// guard in ticket 6, when sign-in creates real users.
//
// The row holds no personal data: a fixed id, a fixed placeholder Google subject and email.

import type { D1Database } from "./d1.ts";

export async function ensureDevUser(
  db: D1Database,
  userId: string,
  now: number,
): Promise<void> {
  await db
    .prepare(
      "INSERT INTO users (id, google_sub, email, created_at) VALUES (?, ?, ?, ?) ON CONFLICT DO NOTHING",
    )
    .bind(userId, "dev-guard", "dev@localhost", now)
    .run();
}
