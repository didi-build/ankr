// The ports src/core needs from the outside world (docs/architecture/overview.md, "Code layers").
// Adapters in src/adapters implement them: d1/ and r2/ for the Worker, memory/ for tests and local
// runs. src/core itself never imports an adapter, a browser API or a Workers API (ADR 0011).
//
// These are the first shapes. The data-layer ticket (EntryRepo) and the photos ticket (PhotoStore)
// may refine them when they add the adapters; the day rules depend only on `Clock`.

import type { DayKey } from "./local-time.ts";
import type { ClosedDay, Entry, Photo, Settings } from "./types.ts";

/** The current time. Injected so the rules can be tested at any instant. */
export interface Clock {
  /** UTC ms. */
  now(): number;
}

/** New UUIDs, for ids the server makes itself (the phone makes entry and photo ids). */
export interface IdSource {
  newId(): string;
}

/**
 * Structured data for one user at a time. Every method takes `userId`, so one user can never read
 * or write another's rows (ADR 0013).
 */
export interface EntryRepo {
  /** Stores an entry; `created` is false when an entry with this id already existed (ADR 0010). */
  putEntry(userId: string, entry: Entry): Promise<{ created: boolean }>;
  getEntry(userId: string, entryId: string): Promise<Entry | null>;
  /** Entries that count for `day`, oldest first. */
  listDay(userId: string, day: DayKey): Promise<Entry[]>;
  /** Entries for the days `from` to `to` inclusive, oldest first. */
  listRange(userId: string, from: DayKey, to: DayKey): Promise<Entry[]>;

  /** Stores a photo record; `created` is false when it already existed. */
  putPhoto(userId: string, photo: Photo): Promise<{ created: boolean }>;
  listPhotos(userId: string, entryId: string): Promise<Photo[]>;
  markPhotoUploaded(userId: string, photoId: string, uploadedAt: number): Promise<void>;

  getClosedDay(userId: string, day: DayKey): Promise<ClosedDay | null>;
  /** Closes a day; a day that is already closed keeps its first close. */
  closeDay(closed: ClosedDay): Promise<ClosedDay>;

  getSettings(userId: string): Promise<Settings | null>;
  putSettings(settings: Settings): Promise<void>;
}

/** Photo bytes (R2 `BUCKET` in the Worker; ADR 0009). Keys come from `photoKey`. */
export interface PhotoStore {
  put(key: string, bytes: Uint8Array, contentType: string): Promise<void>;
  get(key: string): Promise<{ bytes: Uint8Array; contentType: string } | null>;
  delete(key: string): Promise<void>;
}

/** The storage key for a photo: `users/{user_id}/entries/{entry_id}/{photo_id}.jpg` (ADR 0013). */
export function photoKey(userId: string, entryId: string, photoId: string): string {
  return `users/${userId}/entries/${entryId}/${photoId}.jpg`;
}
