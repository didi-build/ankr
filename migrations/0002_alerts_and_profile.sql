-- Settings › My rhythm's nudge settings, and the Google name and photo for the Account sheet
-- (ADR 0027). Declared in docs/privacy/data-map.yml.

-- One row per user who changed a nudge setting; no row means the defaults (src/core/alerts.ts).
-- `prefs` is the JSON of `AlertSettings`, read field by field with defaults, so a new setting
-- needs no migration.
CREATE TABLE alert_settings (
  user_id TEXT PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  prefs TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);

-- As Google last reported them at sign-in (the `profile` scope). Null until the next Google
-- sign-in, and when the account has none.
ALTER TABLE users ADD COLUMN name TEXT;
ALTER TABLE users ADD COLUMN picture_url TEXT;
