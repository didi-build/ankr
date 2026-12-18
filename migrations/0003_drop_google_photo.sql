-- The Google photo address is no longer kept (Didi, 2026-12-18): the app shows a drawn face on the
-- Account button instead, so nothing goes stale when the Google photo changes. See ADR 0027's
-- amendment. Declared in docs/privacy/data-map.yml.
ALTER TABLE users DROP COLUMN picture_url;
