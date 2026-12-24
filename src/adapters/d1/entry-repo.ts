// `EntryRepo` on D1, the Worker's `DB` binding (docs/architecture/overview.md, "Data model"; schema
// in migrations/0001_initial.sql). It passes the same contract tests as the memory adapter
// (test/entry-repo-contract.ts).
//
// - Every query filters on the caller's `userId`; photos have no `user_id` column and reach it
//   through their entry (ADR 0013).
// - `put…` uses `INSERT … ON CONFLICT DO NOTHING`, so a retried upload with the same phone-made id
//   changes nothing (ADR 0010).
// - It stores what it is given. `day` was already computed by src/core; SQL never derives a day,
//   a name or a gap (ADR 0011).
// - Rows are mapped to the camelCase records of src/core/types.ts here and nowhere else.

import { alertsFrom, type AlertSettings } from "../../core/alerts.ts";
import type { DayKey } from "../../core/local-time.ts";
import { routinesFrom, type RoutineRun, type Routines } from "../../core/routines.ts";
import { EntryNotFoundError, assertOwnedBy, type EntryRepo } from "../../core/ports.ts";
import type { ClosedBy, ClosedDay, Entry, Photo, Settings } from "../../core/types.ts";
import type { D1Database } from "./d1.ts";

interface EntryRow {
  id: string;
  user_id: string;
  started_at: number;
  tz: string;
  day: string;
  note: string | null;
  created_at: number;
}

interface PhotoRow {
  id: string;
  entry_id: string;
  taken_at: number;
  position: number;
  r2_key: string;
  width: number;
  height: number;
  bytes: number;
  uploaded_at: number | null;
}

interface DayRow {
  user_id: string;
  day: string;
  closed_at: number;
  closed_by: ClosedBy;
}

interface SettingsRow {
  user_id: string;
  tz: string;
  day_cutoff_minutes: number;
}

const ENTRY_COLUMNS = "id, user_id, started_at, tz, day, note, created_at";
const PHOTO_COLUMNS =
  "p.id, p.entry_id, p.taken_at, p.position, p.r2_key, p.width, p.height, p.bytes, p.uploaded_at";
/** A photo joined to its entry, so the caller's `user_id` can be checked. */
const OWN_PHOTOS = "photos p JOIN entries e ON e.id = p.entry_id AND e.user_id = ?";

export class D1EntryRepo implements EntryRepo {
  readonly #db: D1Database;

  constructor(db: D1Database) {
    this.#db = db;
  }

  async putEntry(userId: string, entry: Entry): Promise<{ created: boolean }> {
    assertOwnedBy(userId, entry);
    const result = await this.#db
      .prepare(
        `INSERT INTO entries (${ENTRY_COLUMNS}) VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (id) DO NOTHING`,
      )
      .bind(
        entry.id,
        userId,
        entry.startedAt,
        entry.tz,
        entry.day,
        entry.note,
        entry.createdAt,
      )
      .run();
    return { created: result.meta.changes > 0 };
  }

  async getEntry(userId: string, entryId: string): Promise<Entry | null> {
    const row = await this.#db
      .prepare(`SELECT ${ENTRY_COLUMNS} FROM entries WHERE id = ? AND user_id = ?`)
      .bind(entryId, userId)
      .first<EntryRow>();
    return row ? toEntry(row) : null;
  }

  async setNote(
    userId: string,
    entryId: string,
    note: string | null,
  ): Promise<{ updated: boolean }> {
    const result = await this.#db
      .prepare("UPDATE entries SET note = ? WHERE id = ? AND user_id = ?")
      .bind(note, entryId, userId)
      .run();
    return { updated: result.meta.changes > 0 };
  }

  async deleteEntry(userId: string, entryId: string): Promise<void> {
    // One batch, photos first: they reach the user through their entry.
    await this.#db.batch([
      this.#db
        .prepare(
          `DELETE FROM photos
           WHERE entry_id IN (SELECT id FROM entries WHERE id = ? AND user_id = ?)`,
        )
        .bind(entryId, userId),
      this.#db
        .prepare("DELETE FROM entries WHERE id = ? AND user_id = ?")
        .bind(entryId, userId),
    ]);
  }

  async listDay(userId: string, day: DayKey): Promise<Entry[]> {
    return this.listRange(userId, day, day);
  }

  async listRange(userId: string, from: DayKey, to: DayKey): Promise<Entry[]> {
    const { results } = await this.#db
      .prepare(
        `SELECT ${ENTRY_COLUMNS} FROM entries
         WHERE user_id = ? AND day BETWEEN ? AND ?
         ORDER BY started_at, id`,
      )
      .bind(userId, from, to)
      .all<EntryRow>();
    return results.map(toEntry);
  }

  async putPhoto(userId: string, photo: Photo): Promise<{ created: boolean }> {
    // One statement: the photo is inserted only when its entry is the caller's. When nothing was
    // inserted, a second read tells "already there" from "not your entry".
    const result = await this.#db
      .prepare(
        `INSERT INTO photos
           (id, entry_id, taken_at, position, r2_key, width, height, bytes, uploaded_at)
         SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?
         WHERE EXISTS (SELECT 1 FROM entries WHERE id = ? AND user_id = ?)
         ON CONFLICT (id) DO NOTHING`,
      )
      .bind(
        photo.id,
        photo.entryId,
        photo.takenAt,
        photo.position,
        photo.r2Key,
        photo.width,
        photo.height,
        photo.bytes,
        photo.uploadedAt,
        photo.entryId,
        userId,
      )
      .run();
    if (result.meta.changes > 0) return { created: true };
    if (!(await this.getEntry(userId, photo.entryId))) throw new EntryNotFoundError();
    return { created: false };
  }

  async getPhoto(userId: string, photoId: string): Promise<Photo | null> {
    const row = await this.#db
      .prepare(`SELECT ${PHOTO_COLUMNS} FROM ${OWN_PHOTOS} WHERE p.id = ?`)
      .bind(userId, photoId)
      .first<PhotoRow>();
    return row ? toPhoto(row) : null;
  }

  async listPhotos(userId: string, entryId: string): Promise<Photo[]> {
    const { results } = await this.#db
      .prepare(
        `SELECT ${PHOTO_COLUMNS} FROM ${OWN_PHOTOS}
         WHERE p.entry_id = ? ORDER BY p.position, p.id`,
      )
      .bind(userId, entryId)
      .all<PhotoRow>();
    return results.map(toPhoto);
  }

  async markPhotoUploaded(
    userId: string,
    photoId: string,
    uploadedAt: number,
  ): Promise<{ updated: boolean }> {
    const result = await this.#db
      .prepare(
        `UPDATE photos SET uploaded_at = COALESCE(uploaded_at, ?)
         WHERE id = ? AND entry_id IN (SELECT id FROM entries WHERE user_id = ?)`,
      )
      .bind(uploadedAt, photoId, userId)
      .run();
    return { updated: result.meta.changes > 0 };
  }

  async getClosedDay(userId: string, day: DayKey): Promise<ClosedDay | null> {
    const row = await this.#db
      .prepare(
        "SELECT user_id, day, closed_at, closed_by FROM days WHERE user_id = ? AND day = ?",
      )
      .bind(userId, day)
      .first<DayRow>();
    return row ? toClosedDay(row) : null;
  }

  async closeDay(userId: string, closed: ClosedDay): Promise<ClosedDay> {
    assertOwnedBy(userId, closed);
    await this.#db
      .prepare(
        `INSERT INTO days (user_id, day, closed_at, closed_by) VALUES (?, ?, ?, ?)
         ON CONFLICT (user_id, day) DO NOTHING`,
      )
      .bind(userId, closed.day, closed.closedAt, closed.closedBy)
      .run();
    const stored = await this.getClosedDay(userId, closed.day);
    if (!stored) throw new Error("closed day was not stored");
    return stored;
  }

  async getSettings(userId: string): Promise<Settings | null> {
    const row = await this.#db
      .prepare("SELECT user_id, tz, day_cutoff_minutes FROM settings WHERE user_id = ?")
      .bind(userId)
      .first<SettingsRow>();
    return row ? toSettings(row) : null;
  }

  async putSettings(userId: string, settings: Settings): Promise<void> {
    assertOwnedBy(userId, settings);
    await this.#db
      .prepare(
        `INSERT INTO settings (user_id, tz, day_cutoff_minutes) VALUES (?, ?, ?)
         ON CONFLICT (user_id) DO UPDATE SET
           tz = excluded.tz, day_cutoff_minutes = excluded.day_cutoff_minutes`,
      )
      .bind(userId, settings.tz, settings.dayCutoffMinutes)
      .run();
  }

  async getAlerts(userId: string): Promise<AlertSettings | null> {
    const row = await this.#db
      .prepare("SELECT prefs FROM alert_settings WHERE user_id = ?")
      .bind(userId)
      .first<{ prefs: string }>();
    return row ? alertsFrom(JSON.parse(row.prefs)) : null;
  }

  async putAlerts(userId: string, alerts: AlertSettings, now: number): Promise<void> {
    await this.#db
      .prepare(
        `INSERT INTO alert_settings (user_id, prefs, updated_at) VALUES (?, ?, ?)
         ON CONFLICT (user_id) DO UPDATE SET
           prefs = excluded.prefs, updated_at = excluded.updated_at`,
      )
      .bind(userId, JSON.stringify(alerts), now)
      .run();
  }

  async getRoutines(userId: string): Promise<Routines | null> {
    const row = await this.#db
      .prepare("SELECT prefs FROM routine_settings WHERE user_id = ?")
      .bind(userId)
      .first<{ prefs: string }>();
    return row ? routinesFrom(JSON.parse(row.prefs)) : null;
  }

  async putRoutines(userId: string, routines: Routines, now: number): Promise<void> {
    await this.#db
      .prepare(
        `INSERT INTO routine_settings (user_id, prefs, updated_at) VALUES (?, ?, ?)
         ON CONFLICT (user_id) DO UPDATE SET
           prefs = excluded.prefs, updated_at = excluded.updated_at`,
      )
      .bind(userId, JSON.stringify(routines), now)
      .run();
  }

  async putRun(userId: string, run: RoutineRun): Promise<"saved" | "stale" | "taken"> {
    assertOwnedBy(userId, run);
    // Replaces only the caller's own row, and only with a newer change. A deleted run always wins
    // and stays (ADR 0040).
    const result = await this.#db
      .prepare(
        `INSERT INTO routine_runs (id, user_id, day, kind, body, updated_at)
         VALUES (?, ?, ?, ?, ?, ?)
         ON CONFLICT (id) DO UPDATE SET
           day = excluded.day, kind = excluded.kind, body = excluded.body,
           updated_at = excluded.updated_at
         WHERE routine_runs.user_id = excluded.user_id
           AND json_extract(routine_runs.body, '$.deleted') IS NULL
           AND (routine_runs.updated_at < excluded.updated_at
             OR json_extract(excluded.body, '$.deleted') IS NOT NULL)`,
      )
      .bind(
        run.id,
        userId,
        run.day,
        run.body.kind,
        JSON.stringify(run.body),
        run.updatedAt,
      )
      .run();
    if (result.meta.changes > 0) return "saved";
    const owner = await this.#db
      .prepare("SELECT user_id FROM routine_runs WHERE id = ?")
      .bind(run.id)
      .first<{ user_id: string }>();
    return owner?.user_id === userId ? "stale" : "taken";
  }

  async listRuns(userId: string, from: DayKey, to: DayKey): Promise<RoutineRun[]> {
    const { results } = await this.#db
      .prepare(
        `SELECT ${RUN_COLUMNS} FROM routine_runs
         WHERE user_id = ? AND day >= ? AND day <= ? ORDER BY day, id`,
      )
      .bind(userId, from, to)
      .all<RunRow>();
    return results.map(toRun);
  }

  async listAllRuns(userId: string): Promise<RoutineRun[]> {
    const { results } = await this.#db
      .prepare(
        `SELECT ${RUN_COLUMNS} FROM routine_runs WHERE user_id = ? ORDER BY day, id`,
      )
      .bind(userId)
      .all<RunRow>();
    return results.map(toRun);
  }

  async listAllEntries(userId: string): Promise<Entry[]> {
    const { results } = await this.#db
      .prepare(
        `SELECT ${ENTRY_COLUMNS} FROM entries WHERE user_id = ? ORDER BY started_at, id`,
      )
      .bind(userId)
      .all<EntryRow>();
    return results.map(toEntry);
  }

  async listAllPhotos(userId: string): Promise<Photo[]> {
    const { results } = await this.#db
      .prepare(
        `SELECT ${PHOTO_COLUMNS} FROM ${OWN_PHOTOS} ORDER BY p.entry_id, p.position, p.id`,
      )
      .bind(userId)
      .all<PhotoRow>();
    return results.map(toPhoto);
  }

  async listClosedDays(userId: string): Promise<ClosedDay[]> {
    const { results } = await this.#db
      .prepare(
        "SELECT user_id, day, closed_at, closed_by FROM days WHERE user_id = ? ORDER BY day",
      )
      .bind(userId)
      .all<DayRow>();
    return results.map(toClosedDay);
  }

  async deleteAll(userId: string): Promise<void> {
    // One batch, so it all goes or none does. Photos first: they reach the user through entries.
    await this.#db.batch([
      this.#db
        .prepare(
          "DELETE FROM photos WHERE entry_id IN (SELECT id FROM entries WHERE user_id = ?)",
        )
        .bind(userId),
      this.#db.prepare("DELETE FROM entries WHERE user_id = ?").bind(userId),
      this.#db.prepare("DELETE FROM days WHERE user_id = ?").bind(userId),
      this.#db.prepare("DELETE FROM settings WHERE user_id = ?").bind(userId),
      this.#db.prepare("DELETE FROM alert_settings WHERE user_id = ?").bind(userId),
      this.#db.prepare("DELETE FROM routine_settings WHERE user_id = ?").bind(userId),
      this.#db.prepare("DELETE FROM routine_runs WHERE user_id = ?").bind(userId),
    ]);
  }
}

interface RunRow {
  id: string;
  user_id: string;
  day: string;
  body: string;
  updated_at: number;
}

const RUN_COLUMNS = "id, user_id, day, body, updated_at";

function toRun(row: RunRow): RoutineRun {
  return {
    id: row.id,
    userId: row.user_id,
    day: row.day,
    body: JSON.parse(row.body),
    updatedAt: row.updated_at,
  };
}

function toEntry(row: EntryRow): Entry {
  return {
    id: row.id,
    userId: row.user_id,
    startedAt: row.started_at,
    tz: row.tz,
    day: row.day,
    note: row.note,
    createdAt: row.created_at,
  };
}

function toPhoto(row: PhotoRow): Photo {
  return {
    id: row.id,
    entryId: row.entry_id,
    takenAt: row.taken_at,
    position: row.position,
    r2Key: row.r2_key,
    width: row.width,
    height: row.height,
    bytes: row.bytes,
    uploadedAt: row.uploaded_at,
  };
}

function toClosedDay(row: DayRow): ClosedDay {
  return {
    userId: row.user_id,
    day: row.day,
    closedAt: row.closed_at,
    closedBy: row.closed_by,
  };
}

function toSettings(row: SettingsRow): Settings {
  return { userId: row.user_id, tz: row.tz, dayCutoffMinutes: row.day_cutoff_minutes };
}
