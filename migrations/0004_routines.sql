-- The wake alarm and time commitments (ADR 0031). Declared in docs/privacy/data-map.yml.

-- One row per user who set them up; no row means the defaults (src/core/routines.ts). `prefs` is
-- the JSON of `Routines` (wake alarm, commitments and their get-ready tasks), read field by field
-- with defaults, so a new setting needs no migration.
CREATE TABLE routine_settings (
  user_id TEXT PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  prefs TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);

-- One row per alarm per morning: the wake alarm's rings, snoozes and "Still up?", or a
-- commitment's checklist (each task done, skipped or done later, with times) and arrival.
-- `id` is made on the phone (ADR 0010). `body` is the JSON of `RunBody`. A PUT with a later
-- `updated_at` (the phone's clock) replaces the row; an older one is ignored.
CREATE TABLE routine_runs (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  day TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('wake', 'commitment')),
  body TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE INDEX routine_runs_user_day ON routine_runs (user_id, day);
