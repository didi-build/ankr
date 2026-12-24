// The ports src/core needs from the outside world (docs/architecture/overview.md, "Code layers").
// Adapters in src/adapters implement them: d1/ and r2/ for the Worker, memory/ for tests and local
// runs. src/core itself never imports an adapter, a browser API or a Workers API (ADR 0011).
//
// `EntryRepo` is implemented by src/adapters/d1 and src/adapters/memory, which pass the same
// contract tests (test/entry-repo-contract.ts); `PhotoStore` by src/adapters/r2 and
// src/adapters/memory (test/photo-store-contract.ts). The day rules depend only on `Clock`.

import type { AlertSettings } from "./alerts.ts";
import type { DayKey } from "./local-time.ts";
import type { RoutineRun, Routines } from "./routines.ts";
import type {
  ClosedDay,
  Entry,
  Passkey,
  Photo,
  Session,
  Settings,
  User,
} from "./types.ts";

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
  /** Replaces an entry's note; `updated` is false when `userId` has no such entry. */
  setNote(
    userId: string,
    entryId: string,
    note: string | null,
  ): Promise<{ updated: boolean }>;
  /** Removes an entry and its photo records (ADR 0040). One that isn't `userId`'s stays. */
  deleteEntry(userId: string, entryId: string): Promise<void>;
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

  /** Settings › Nudges (ADR 0027); null when the user never changed them (the defaults). */
  getAlerts(userId: string): Promise<AlertSettings | null>;
  /** Creates or replaces them. */
  putAlerts(userId: string, alerts: AlertSettings, now: number): Promise<void>;

  /** The wake alarm and time commitments (ADR 0031); null when never set (the defaults). */
  getRoutines(userId: string): Promise<Routines | null>;
  /** Creates or replaces them. */
  putRoutines(userId: string, routines: Routines, now: number): Promise<void>;
  /**
   * Stores one alarm's run, keyed by its phone-made id. A run already stored with a later or equal
   * `updatedAt` is kept (`stale`, so a late retry can't undo a newer change); `taken` means the
   * id is another user's run. A deleted run (ADR 0040) replaces any copy and is never replaced.
   */
  putRun(userId: string, run: RoutineRun): Promise<"saved" | "stale" | "taken">;
  /** Runs for the days `from` to `to` inclusive, by day then id. */
  listRuns(userId: string, from: DayKey, to: DayKey): Promise<RoutineRun[]>;

  // Export and Delete account (ADR 0020).
  /** Every entry of the user's, oldest first. */
  listAllEntries(userId: string): Promise<Entry[]>;
  /** Every photo of the user's, by entry id, then `position`. */
  listAllPhotos(userId: string): Promise<Photo[]>;
  /** Every day the user closed, oldest first. */
  listClosedDays(userId: string): Promise<ClosedDay[]>;
  /** Every run of the user's, by day then id. */
  listAllRuns(userId: string): Promise<RoutineRun[]>;
  /** Removes the user's entries, photo records, closed days, settings (nudge settings and
   * routines too) and runs. Other users' stay. */
  deleteAll(userId: string): Promise<void>;
}

/**
 * Users, passkeys and sessions, for sign-in (ADR 0012). Implemented by src/adapters/d1 and
 * src/adapters/memory, which pass the same contract tests (test/auth-store-contract.ts).
 *
 * Unlike `EntryRepo`, three lookups start from something other than a user id, because sign-in is
 * how the Worker learns who the caller is: a Google subject, a passkey's credential id, or a
 * session hash. Every write and every other read is scoped to one user (ADR 0013).
 */
export interface AuthStore {
  /**
   * The user for this Google account, made with `newUser.id` if there is none yet. An existing
   * user keeps their id and creation time; their email, name and photo are updated to what Google
   * reports now.
   */
  signInWithGoogle(newUser: User): Promise<User>;
  getUser(userId: string): Promise<User | null>;

  /** Stores a new passkey; `created` is false when the credential id is already stored. */
  addPasskey(userId: string, passkey: Passkey): Promise<{ created: boolean }>;
  listPasskeys(userId: string): Promise<Passkey[]>;
  /** Looks a passkey up by its credential id, for usernameless sign-in. */
  findPasskey(credentialId: string): Promise<Passkey | null>;
  /** Records a passkey sign-in: the new signature counter and when. */
  touchPasskey(
    userId: string,
    credentialId: string,
    signCount: number,
    usedAt: number,
  ): Promise<void>;

  createSession(userId: string, session: Session): Promise<void>;
  /** The session with this hash, expired or not; the caller checks `expiresAt`. */
  findSession(idHash: string): Promise<Session | null>;
  /** Moves a session's end later (sessions are refreshed on use). */
  extendSession(userId: string, idHash: string, expiresAt: number): Promise<void>;
  deleteSession(userId: string, idHash: string): Promise<void>;

  /** Removes the user's passkeys, sessions and user row (Delete account, ADR 0020). */
  deleteUser(userId: string): Promise<void>;
  /**
   * Removes every user's sessions that ended at or before `now` (the retention purge, ADR 0020);
   * answers how many went.
   */
  purgeExpiredSessions(now: number): Promise<number>;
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

/** A stored photo file, as `PhotoStore.get` answers it: a stream, so the Worker never buffers it. */
export interface StoredPhoto {
  body: ReadableStream<Uint8Array>;
  /** Bytes. */
  size: number;
  contentType: string;
}

/**
 * Photo files (R2 `BUCKET` in the Worker, ADR 0009; src/adapters/r2 and src/adapters/memory pass
 * the same contract, test/photo-store-contract.ts). Keys come from `photoKey`, so every key sits
 * under its user's prefix (ADR 0013). The store knows nothing about users: the Worker checks
 * ownership in `EntryRepo` before it reads or writes a key.
 */
export interface PhotoStore {
  /** Stores the file, replacing any file at `key`. */
  put(key: string, bytes: Uint8Array, contentType: string): Promise<void>;
  /** The file at `key`, or null when there is none. */
  get(key: string): Promise<StoredPhoto | null>;
  /** Removes the file at `key`; a missing key is not an error. */
  delete(key: string): Promise<void>;
  /**
   * Removes every file whose key starts with `prefix`, however many, and answers how many went.
   * `prefix` comes from `userPrefix` (Delete account, ADR 0020) or `entryPrefix` (one log,
   * ADR 0040).
   */
  deleteUnder(prefix: string): Promise<number>;
}

/** The start of every storage key of one user's: `users/{user_id}/` (ADR 0013). */
export function userPrefix(userId: string): string {
  return `users/${userId}/`;
}

/** The start of every storage key of one entry's photos: `users/{user_id}/entries/{entry_id}/`. */
export function entryPrefix(userId: string, entryId: string): string {
  return `${userPrefix(userId)}entries/${entryId}/`;
}

/** The storage key for a photo: `users/{user_id}/entries/{entry_id}/{photo_id}.jpg` (ADR 0013). */
export function photoKey(userId: string, entryId: string, photoId: string): string {
  return `${entryPrefix(userId, entryId)}${photoId}.jpg`;
}
