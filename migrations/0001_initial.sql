-- Ankr's first schema: the seven v1 tables (docs/architecture/overview.md, "Data model").
--
-- Rules this schema follows:
-- - Every row of user data reaches a user: a `user_id` column, or (photos) through its entry
--   (ADR 0013). Deleting a user cascades to all of their rows.
-- - Entry and photo ids are UUIDs made on the phone, so a retried upload hits the primary key and
--   is ignored, never doubled (ADR 0010).
-- - `entries.day` is computed by src/core (`dayFor`) when the Worker stores an entry, never by SQL.
-- - Names, gaps and windows are derived on read by src/core and are not stored (ADR 0011).
-- - Times are UTC milliseconds (INTEGER); days are `YYYY-MM-DD` (TEXT).
-- Every table and column here is declared in docs/privacy/data-map.yml (ADR 0016).

CREATE TABLE users (
  id TEXT PRIMARY KEY,
  google_sub TEXT NOT NULL UNIQUE,
  email TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE entries (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  started_at INTEGER NOT NULL,
  tz TEXT NOT NULL,
  day TEXT NOT NULL,
  note TEXT,
  created_at INTEGER NOT NULL
);

CREATE INDEX entries_user_day ON entries (user_id, day, started_at);

CREATE TABLE photos (
  id TEXT PRIMARY KEY,
  entry_id TEXT NOT NULL REFERENCES entries (id) ON DELETE CASCADE,
  taken_at INTEGER NOT NULL,
  position INTEGER NOT NULL,
  r2_key TEXT NOT NULL,
  width INTEGER NOT NULL,
  height INTEGER NOT NULL,
  bytes INTEGER NOT NULL,
  uploaded_at INTEGER
);

CREATE INDEX photos_entry ON photos (entry_id, position);

-- A row exists only for a closed day.
CREATE TABLE days (
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  day TEXT NOT NULL,
  closed_at INTEGER NOT NULL,
  closed_by TEXT NOT NULL CHECK (closed_by IN ('bed', 'auto')),
  PRIMARY KEY (user_id, day)
);

CREATE TABLE settings (
  user_id TEXT PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  tz TEXT NOT NULL,
  day_cutoff_minutes INTEGER NOT NULL DEFAULT 300
);

-- Public keys only; the private key never leaves the phone (ADR 0012).
CREATE TABLE passkeys (
  credential_id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  public_key TEXT NOT NULL,
  sign_count INTEGER NOT NULL DEFAULT 0,
  transports TEXT,
  created_at INTEGER NOT NULL,
  last_used_at INTEGER
);

CREATE INDEX passkeys_user ON passkeys (user_id);

-- Only a hash of the cookie value is stored, so a database leak can't be replayed as a session.
CREATE TABLE sessions (
  id_hash TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  expires_at INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE INDEX sessions_user ON sessions (user_id);
CREATE INDEX sessions_expires ON sessions (expires_at);
