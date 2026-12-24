// `EntryRepo` in memory (docs/architecture/overview.md, "Code layers"). Used by Worker handler
// tests and local runs with no database. It passes the same contract tests as the D1 adapter
// (test/entry-repo-contract.ts), so code tested against it behaves the same on D1.
//
// It keeps copies, never the caller's objects, so a caller changing a record after `put…` cannot
// change what is stored.

import type { DayKey } from "../../core/local-time.ts";
import { EntryNotFoundError, assertOwnedBy, type EntryRepo } from "../../core/ports.ts";
import { alertsFrom, type AlertSettings } from "../../core/alerts.ts";
import {
  isDeletedRun,
  routinesFrom,
  type RoutineRun,
  type Routines,
} from "../../core/routines.ts";
import type { ClosedDay, Entry, Photo, Settings } from "../../core/types.ts";

/** Oldest first; ties broken by id so the order is stable (the D1 adapter sorts the same way). */
function byStartThenId(a: Entry, b: Entry): number {
  return a.startedAt - b.startedAt || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
}

export class MemoryEntryRepo implements EntryRepo {
  readonly #entries = new Map<string, Entry>();
  readonly #photos = new Map<string, Photo>();
  /** Keyed by `${userId}|${day}`. */
  readonly #closedDays = new Map<string, ClosedDay>();
  readonly #settings = new Map<string, Settings>();
  readonly #alerts = new Map<string, AlertSettings>();
  /** When each user's nudge settings changed, as D1's `updated_at` keeps it. */
  readonly #alertsUpdatedAt = new Map<string, number>();
  readonly #routines = new Map<string, Routines>();
  /** When each user's routines changed, as D1's `updated_at` keeps it. */
  readonly #routinesUpdatedAt = new Map<string, number>();
  /** Keyed by run id, across users, as D1's primary key is. */
  readonly #runs = new Map<string, RoutineRun>();

  async putEntry(userId: string, entry: Entry): Promise<{ created: boolean }> {
    assertOwnedBy(userId, entry);
    if (this.#entries.has(entry.id)) return { created: false };
    this.#entries.set(entry.id, { ...entry });
    return { created: true };
  }

  async getEntry(userId: string, entryId: string): Promise<Entry | null> {
    return copy(this.#ownEntry(userId, entryId));
  }

  async setNote(
    userId: string,
    entryId: string,
    note: string | null,
  ): Promise<{ updated: boolean }> {
    const entry = this.#ownEntry(userId, entryId);
    if (!entry) return { updated: false };
    entry.note = note;
    return { updated: true };
  }

  async deleteEntry(userId: string, entryId: string): Promise<void> {
    if (!this.#ownEntry(userId, entryId)) return;
    for (const [id, photo] of this.#photos) {
      if (photo.entryId === entryId) this.#photos.delete(id);
    }
    this.#entries.delete(entryId);
  }

  async listDay(userId: string, day: DayKey): Promise<Entry[]> {
    return this.listRange(userId, day, day);
  }

  async listRange(userId: string, from: DayKey, to: DayKey): Promise<Entry[]> {
    return [...this.#entries.values()]
      .filter((e) => e.userId === userId && e.day >= from && e.day <= to)
      .sort(byStartThenId)
      .map((e) => ({ ...e }));
  }

  async putPhoto(userId: string, photo: Photo): Promise<{ created: boolean }> {
    if (!this.#ownEntry(userId, photo.entryId)) throw new EntryNotFoundError();
    if (this.#photos.has(photo.id)) return { created: false };
    this.#photos.set(photo.id, { ...photo });
    return { created: true };
  }

  async getPhoto(userId: string, photoId: string): Promise<Photo | null> {
    return copy(this.#ownPhoto(userId, photoId));
  }

  async listPhotos(userId: string, entryId: string): Promise<Photo[]> {
    if (!this.#ownEntry(userId, entryId)) return [];
    return [...this.#photos.values()]
      .filter((p) => p.entryId === entryId)
      .sort((a, b) => a.position - b.position || (a.id < b.id ? -1 : 1))
      .map((p) => ({ ...p }));
  }

  async markPhotoUploaded(
    userId: string,
    photoId: string,
    uploadedAt: number,
  ): Promise<{ updated: boolean }> {
    const photo = this.#ownPhoto(userId, photoId);
    if (!photo) return { updated: false };
    photo.uploadedAt ??= uploadedAt;
    return { updated: true };
  }

  async getClosedDay(userId: string, day: DayKey): Promise<ClosedDay | null> {
    return copy(this.#closedDays.get(dayKey(userId, day)));
  }

  async closeDay(userId: string, closed: ClosedDay): Promise<ClosedDay> {
    assertOwnedBy(userId, closed);
    const key = dayKey(userId, closed.day);
    const existing = this.#closedDays.get(key);
    if (existing) return { ...existing };
    this.#closedDays.set(key, { ...closed });
    return { ...closed };
  }

  async getSettings(userId: string): Promise<Settings | null> {
    return copy(this.#settings.get(userId));
  }

  async listAllEntries(userId: string): Promise<Entry[]> {
    return [...this.#entries.values()]
      .filter((e) => e.userId === userId)
      .sort(byStartThenId)
      .map((e) => ({ ...e }));
  }

  async listAllPhotos(userId: string): Promise<Photo[]> {
    return [...this.#photos.values()]
      .filter((p) => this.#ownEntry(userId, p.entryId))
      .sort(
        (a, b) =>
          compare(a.entryId, b.entryId) ||
          a.position - b.position ||
          compare(a.id, b.id),
      )
      .map((p) => ({ ...p }));
  }

  async listClosedDays(userId: string): Promise<ClosedDay[]> {
    return [...this.#closedDays.values()]
      .filter((d) => d.userId === userId)
      .sort((a, b) => compare(a.day, b.day))
      .map((d) => ({ ...d }));
  }

  async deleteAll(userId: string): Promise<void> {
    for (const [id, photo] of this.#photos) {
      if (this.#ownEntry(userId, photo.entryId)) this.#photos.delete(id);
    }
    for (const [id, entry] of this.#entries) {
      if (entry.userId === userId) this.#entries.delete(id);
    }
    for (const [key, closed] of this.#closedDays) {
      if (closed.userId === userId) this.#closedDays.delete(key);
    }
    this.#settings.delete(userId);
    this.#alerts.delete(userId);
    this.#alertsUpdatedAt.delete(userId);
    this.#routines.delete(userId);
    this.#routinesUpdatedAt.delete(userId);
    for (const [id, run] of this.#runs) {
      if (run.userId === userId) this.#runs.delete(id);
    }
  }

  async getRoutines(userId: string): Promise<Routines | null> {
    const routines = this.#routines.get(userId);
    return routines ? routinesFrom(structuredClone(routines)) : null;
  }

  async putRoutines(userId: string, routines: Routines, now: number): Promise<void> {
    this.#routines.set(userId, structuredClone(routines));
    this.#routinesUpdatedAt.set(userId, now);
  }

  async putRun(userId: string, run: RoutineRun): Promise<"saved" | "stale" | "taken"> {
    assertOwnedBy(userId, run);
    const stored = this.#runs.get(run.id);
    if (stored && stored.userId !== userId) return "taken";
    if (stored && isDeletedRun(stored.body)) return "stale";
    if (stored && stored.updatedAt >= run.updatedAt && !isDeletedRun(run.body)) {
      return "stale";
    }
    this.#runs.set(run.id, structuredClone(run));
    return "saved";
  }

  async listRuns(userId: string, from: DayKey, to: DayKey): Promise<RoutineRun[]> {
    return (await this.listAllRuns(userId)).filter((r) => r.day >= from && r.day <= to);
  }

  async listAllRuns(userId: string): Promise<RoutineRun[]> {
    return [...this.#runs.values()]
      .filter((r) => r.userId === userId)
      .sort((a, b) =>
        a.day < b.day ? -1 : a.day > b.day ? 1 : a.id < b.id ? -1 : a.id > b.id ? 1 : 0,
      )
      .map((r) => structuredClone(r));
  }

  async getAlerts(userId: string): Promise<AlertSettings | null> {
    const alerts = this.#alerts.get(userId);
    return alerts ? alertsFrom(alerts) : null;
  }

  async putAlerts(userId: string, alerts: AlertSettings, now: number): Promise<void> {
    this.#alerts.set(userId, alertsFrom(alerts));
    this.#alertsUpdatedAt.set(userId, now);
  }

  async putSettings(userId: string, settings: Settings): Promise<void> {
    assertOwnedBy(userId, settings);
    this.#settings.set(userId, { ...settings });
  }

  #ownEntry(userId: string, entryId: string): Entry | undefined {
    const entry = this.#entries.get(entryId);
    return entry?.userId === userId ? entry : undefined;
  }

  #ownPhoto(userId: string, photoId: string): Photo | undefined {
    const photo = this.#photos.get(photoId);
    return photo && this.#ownEntry(userId, photo.entryId) ? photo : undefined;
  }
}

function compare(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

function dayKey(userId: string, day: DayKey): string {
  return `${userId}|${day}`;
}

function copy<T extends object>(record: T | undefined): T | null {
  return record ? { ...record } : null;
}
