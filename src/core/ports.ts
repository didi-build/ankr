// The ports src/core needs from the outside world (docs/architecture/overview.md, "Code layers").
// Adapters in src/adapters implement them: d1/ and r2/ for the Worker, memory/ for tests and local
// runs. src/core itself never imports an adapter, a browser API or a Workers API (ADR 0011).
//
// `EntryRepo` is implemented by src/adapters/d1 and src/adapters/memory, which pass the same
// contract tests (test/entry-repo-contract.ts). The photos ticket may still refine `PhotoStore`
// when it adds the R2 adapter; the day rules depend only on `Clock`.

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
 * Structured data for one user at a time. Every method takes `userId` first, so one user can never
 * read or write another's rows (ADR 0013): a read of another user's row answers as if it did not
 * exist. A record whose own `userId` differs from the `userId` argument is refused with
 * `UserMismatchError`.
 *
 * Entry and photo ids are made on the phone and are unique across all users, so `put…` is
 * insert-if-absent: a repeat answers `created: false` and changes nothing (ADR 0010). `created:
 * false` alone does not mean the caller owns the row; the Worker reads it back with `getEntry` or
 * `getPhoto` to tell a retry from a clash with another user's id.
 */
export interface EntryRepo {
  /** Stores an entry; `created` is false when an entry with this id already existed. */
  putEntry(userId: string, entry: Entry): Promise<{ created: boolean }>;
  getEntry(userId: string, entryId: string): Promise<Entry | null>;
  /** Entries that count for `day`, oldest first. */
  listDay(userId: string, day: DayKey): Promise<Entry[]>;
  /** Entries for the days `from` to `to` inclusive, oldest first. */
  listRange(userId: string, from: DayKey, to: DayKey): Promise<Entry[]>;

  /**
   * Stores a photo record; `created` is false when it already existed. Refused with
   * `EntryNotFoundError` when the photo's entry is not one of `userId`'s.
   */
  putPhoto(userId: string, photo: Photo): Promise<{ created: boolean }>;
  getPhoto(userId: string, photoId: string): Promise<Photo | null>;
  /** The entry's photos in `position` order; empty for another user's entry. */
  listPhotos(userId: string, entryId: string): Promise<Photo[]>;
  /**
   * Records that R2 has the photo's bytes. A repeat keeps the first time. `updated` is false when
   * `userId` has no such photo.
   */
  markPhotoUploaded(
    userId: string,
    photoId: string,
    uploadedAt: number,
  ): Promise<{ updated: boolean }>;

  getClosedDay(userId: string, day: DayKey): Promise<ClosedDay | null>;
  /** Closes a day; a day that is already closed keeps its first close, which is returned. */
  closeDay(userId: string, closed: ClosedDay): Promise<ClosedDay>;

  getSettings(userId: string): Promise<Settings | null>;
  /** Creates or replaces the user's settings. */
  putSettings(userId: string, settings: Settings): Promise<void>;
}

/** A record passed to `EntryRepo` belongs to a different user than the `userId` argument. */
export class UserMismatchError extends Error {
  constructor() {
    super("record belongs to a different user than the caller");
    this.name = "UserMismatchError";
  }
}

/** A photo was stored for an entry that does not exist or is not the caller's. */
export class EntryNotFoundError extends Error {
  constructor() {
    super("entry not found for this user");
    this.name = "EntryNotFoundError";
  }
}

/** Throws `UserMismatchError` unless `record` belongs to `userId`. Shared by the adapters. */
export function assertOwnedBy(userId: string, record: { userId: string }): void {
  if (record.userId !== userId) throw new UserMismatchError();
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
