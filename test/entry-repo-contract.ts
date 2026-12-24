// The behaviour every `EntryRepo` adapter must have (src/core/ports.ts). Not a test file itself:
// test/entry-repo-memory.test.ts (unit) and test/entry-repo-d1.test.ts (integration, local D1)
// each run it against their adapter, so the memory fake used by handler tests can't drift from D1.
//
// It covers insert-if-absent for phone-made ids (ADR 0010), ordering, and that one user can never
// read or change another user's rows (ADR 0013).
import { randomUUID } from "node:crypto";
import { describe, expect, it } from "vitest";

import { DEFAULT_ALERTS } from "../src/core/alerts.ts";
import { DEFAULT_ROUTINES, type RoutineRun } from "../src/core/routines.ts";
import {
  EntryNotFoundError,
  UserMismatchError,
  photoKey,
  type EntryRepo,
} from "../src/core/ports.ts";
import type { Entry, Photo } from "../src/core/types.ts";

export interface RepoHarness {
  repo: EntryRepo;
  /** Makes a user the repo can store rows for (a `users` row on D1) and returns their id. */
  newUser(): Promise<string>;
}

const T0 = Date.parse("2026-12-14T14:30:00Z");
const MIN = 60_000;

export function entryFor(userId: string, overrides: Partial<Entry> = {}): Entry {
  return {
    id: randomUUID(),
    userId,
    startedAt: T0,
    tz: "America/Toronto",
    day: "2026-12-14",
    note: null,
    createdAt: T0 + 5_000,
    ...overrides,
  };
}

export function photoFor(
  userId: string,
  entryId: string,
  overrides: Partial<Photo> = {},
): Photo {
  const id = overrides.id ?? randomUUID();
  return {
    id,
    entryId,
    takenAt: T0,
    position: 0,
    r2Key: photoKey(userId, entryId, id),
    width: 1600,
    height: 1200,
    bytes: 310_000,
    uploadedAt: null,
    ...overrides,
  };
}

export function entryRepoContract(
  name: string,
  setUp: () => Promise<RepoHarness>,
): void {
  describe(`EntryRepo contract: ${name}`, () => {
    describe("entries", () => {
      it("stores an entry and reads every field back, including an empty note", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const entry = entryFor(user, { note: null });
        expect(await repo.putEntry(user, entry)).toEqual({ created: true });
        expect(await repo.getEntry(user, entry.id)).toEqual(entry);
      });

      it("ignores a repeat with the same phone-made id and keeps the first", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const entry = entryFor(user, { note: "first" });
        await repo.putEntry(user, entry);
        expect(await repo.putEntry(user, { ...entry, note: "retry" })).toEqual({
          created: false,
        });
        expect((await repo.getEntry(user, entry.id))?.note).toBe("first");
        expect(await repo.listDay(user, entry.day)).toHaveLength(1);
      });

      it("answers null for an unknown entry", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        expect(await repo.getEntry(user, randomUUID())).toBeNull();
      });

      it("refuses an entry whose userId is not the caller's", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        await expect(repo.putEntry(a, entryFor(b))).rejects.toBeInstanceOf(
          UserMismatchError,
        );
        expect(await repo.listDay(a, "2026-12-14")).toEqual([]);
        expect(await repo.listDay(b, "2026-12-14")).toEqual([]);
      });

      it("lists one day's entries oldest first, ties by id, leaving other days out", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const late = entryFor(user, { startedAt: T0 + 300 * MIN });
        const early = entryFor(user, { startedAt: T0 });
        const tieA = entryFor(user, {
          id: "00000000-0000-4000-8000-00000000000a",
          startedAt: T0 + MIN,
        });
        const tieB = entryFor(user, {
          id: "00000000-0000-4000-8000-00000000000b",
          startedAt: T0 + MIN,
        });
        const nextDay = entryFor(user, {
          day: "2026-12-15",
          startedAt: T0 + 1440 * MIN,
        });
        for (const e of [late, tieB, nextDay, early, tieA])
          await repo.putEntry(user, e);

        expect((await repo.listDay(user, "2026-12-14")).map((e) => e.id)).toEqual([
          early.id,
          tieA.id,
          tieB.id,
          late.id,
        ]);
      });

      it("lists a range of days inclusive at both ends", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const days = ["2026-12-12", "2026-12-13", "2026-12-14", "2026-12-15"];
        const entries = days.map((day, i) =>
          entryFor(user, { day, startedAt: T0 + i * 1440 * MIN }),
        );
        for (const e of entries) await repo.putEntry(user, e);

        const range = await repo.listRange(user, "2026-12-13", "2026-12-14");
        expect(range.map((e) => e.day)).toEqual(["2026-12-13", "2026-12-14"]);
        expect(await repo.listRange(user, "2026-12-16", "2026-12-20")).toEqual([]);
      });
    });

    describe("changing and deleting an entry (ADR 0040)", () => {
      it("replaces the note, takes it away, and leaves the rest as it was", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const entry = entryFor(user, { note: "Soup" });
        await repo.putEntry(user, entry);
        expect(await repo.setNote(user, entry.id, "Soup and toast")).toEqual({
          updated: true,
        });
        expect(await repo.getEntry(user, entry.id)).toEqual({
          ...entry,
          note: "Soup and toast",
        });
        await repo.setNote(user, entry.id, null);
        expect((await repo.getEntry(user, entry.id))?.note).toBeNull();
        expect(await repo.setNote(user, randomUUID(), "x")).toEqual({ updated: false });
      });

      it("deletes the entry with its photo records only, and a repeat is fine", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const [gone, stays] = [entryFor(user), entryFor(user)];
        const [goneHas, staysHas] = [photoFor(user, gone.id), photoFor(user, stays.id)];
        for (const e of [gone, stays]) await repo.putEntry(user, e);
        for (const p of [goneHas, staysHas]) await repo.putPhoto(user, p);

        await repo.deleteEntry(user, gone.id);
        await repo.deleteEntry(user, gone.id);

        expect(await repo.listAllEntries(user)).toEqual([stays]);
        expect(await repo.listAllPhotos(user)).toEqual([staysHas]);
      });

      it("never touches another user's entry", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        const entry = entryFor(a, { note: "A's lunch" });
        const photo = photoFor(a, entry.id);
        await repo.putEntry(a, entry);
        await repo.putPhoto(a, photo);
        expect(await repo.setNote(b, entry.id, "B's")).toEqual({ updated: false });
        await repo.deleteEntry(b, entry.id);
        expect(await repo.getEntry(a, entry.id)).toEqual(entry);
        expect(await repo.listPhotos(a, entry.id)).toEqual([photo]);
      });
    });

    describe("photos", () => {
      it("stores photo records, ignores a repeat, and lists them by position", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const entry = entryFor(user);
        await repo.putEntry(user, entry);
        const second = photoFor(user, entry.id, { position: 1, takenAt: T0 + MIN });
        const first = photoFor(user, entry.id, { position: 0 });

        expect(await repo.putPhoto(user, second)).toEqual({ created: true });
        expect(await repo.putPhoto(user, first)).toEqual({ created: true });
        expect(await repo.putPhoto(user, { ...first, width: 1 })).toEqual({
          created: false,
        });

        expect(await repo.listPhotos(user, entry.id)).toEqual([first, second]);
        expect(await repo.getPhoto(user, first.id)).toEqual(first);
        expect(await repo.getPhoto(user, randomUUID())).toBeNull();
      });

      it("refuses a photo for an entry that doesn't exist", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        await expect(
          repo.putPhoto(user, photoFor(user, randomUUID())),
        ).rejects.toBeInstanceOf(EntryNotFoundError);
      });

      it("marks a photo uploaded once and keeps the first time on a repeat", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const entry = entryFor(user);
        const photo = photoFor(user, entry.id);
        await repo.putEntry(user, entry);
        await repo.putPhoto(user, photo);

        expect(await repo.markPhotoUploaded(user, photo.id, T0 + MIN)).toEqual({
          updated: true,
        });
        expect(await repo.markPhotoUploaded(user, photo.id, T0 + 9 * MIN)).toEqual({
          updated: true,
        });
        expect((await repo.getPhoto(user, photo.id))?.uploadedAt).toBe(T0 + MIN);
        expect(await repo.markPhotoUploaded(user, randomUUID(), T0)).toEqual({
          updated: false,
        });
      });
    });

    describe("closed days", () => {
      it("answers null for an open day, then keeps the first close", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        const day = "2026-12-14";
        expect(await repo.getClosedDay(user, day)).toBeNull();

        const bed = {
          userId: user,
          day,
          closedAt: T0 + 600 * MIN,
          closedBy: "bed" as const,
        };
        expect(await repo.closeDay(user, bed)).toEqual(bed);
        const auto = { ...bed, closedAt: T0 + 700 * MIN, closedBy: "auto" as const };
        expect(await repo.closeDay(user, auto)).toEqual(bed);
        expect(await repo.getClosedDay(user, day)).toEqual(bed);
      });

      it("refuses to close a day for another user", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        const closed = {
          userId: b,
          day: "2026-12-14",
          closedAt: T0,
          closedBy: "bed" as const,
        };
        await expect(repo.closeDay(a, closed)).rejects.toBeInstanceOf(
          UserMismatchError,
        );
        expect(await repo.getClosedDay(b, "2026-12-14")).toBeNull();
      });
    });

    describe("settings", () => {
      it("answers null before any settings, then creates and replaces them", async () => {
        const { repo, newUser } = await setUp();
        const user = await newUser();
        expect(await repo.getSettings(user)).toBeNull();

        await repo.putSettings(user, {
          userId: user,
          tz: "America/Toronto",
          dayCutoffMinutes: 300,
        });
        await repo.putSettings(user, {
          userId: user,
          tz: "Europe/Paris",
          dayCutoffMinutes: 240,
        });
        expect(await repo.getSettings(user)).toEqual({
          userId: user,
          tz: "Europe/Paris",
          dayCutoffMinutes: 240,
        });
      });

      it("refuses settings whose userId is not the caller's", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        await expect(
          repo.putSettings(a, { userId: b, tz: "UTC", dayCutoffMinutes: 300 }),
        ).rejects.toBeInstanceOf(UserMismatchError);
      });
    });

    describe("nudge settings (ADR 0027)", () => {
      it("answers null before any, then creates and replaces them, per user", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        expect(await repo.getAlerts(a)).toBeNull();
        await repo.putAlerts(a, DEFAULT_ALERTS, T0);
        const changed = { ...DEFAULT_ALERTS, nudgesOn: false, nudgeAfterMinutes: 120 };
        await repo.putAlerts(a, changed, T0 + MIN);
        expect(await repo.getAlerts(a)).toEqual(changed);
        expect(await repo.getAlerts(b)).toBeNull();
      });

      it("go with Delete account", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        await repo.putAlerts(a, DEFAULT_ALERTS, T0);
        await repo.putAlerts(b, DEFAULT_ALERTS, T0);
        await repo.deleteAll(a);
        expect(await repo.getAlerts(a)).toBeNull();
        expect(await repo.getAlerts(b)).toEqual(DEFAULT_ALERTS);
      });
    });

    describe("routines and runs (ADR 0031)", () => {
      const runFor = (
        userId: string,
        overrides: Partial<RoutineRun> = {},
      ): RoutineRun => ({
        id: randomUUID(),
        userId,
        day: "2026-12-14",
        body: {
          kind: "wake",
          rangAt: T0,
          snoozes: 1,
          upAt: T0 + 9 * MIN,
          stillUpAt: null,
          rangAgain: false,
        },
        updatedAt: T0,
        ...overrides,
      });

      it("answers null before any routines, then creates and replaces them, per user", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        expect(await repo.getRoutines(a)).toBeNull();
        await repo.putRoutines(a, DEFAULT_ROUTINES, T0);
        const changed = {
          ...DEFAULT_ROUTINES,
          wake: { ...DEFAULT_ROUTINES.wake, on: true, minutes: 420, days: 31 },
        };
        await repo.putRoutines(a, changed, T0 + MIN);
        expect(await repo.getRoutines(a)).toEqual(changed);
        expect(await repo.getRoutines(b)).toBeNull();
      });

      it("keeps the newest version of a run and ignores an older retry", async () => {
        const { repo, newUser } = await setUp();
        const a = await newUser();
        const first = runFor(a);
        expect(await repo.putRun(a, first)).toBe("saved");
        const newer = {
          ...first,
          body: { ...first.body, snoozes: 2 },
          updatedAt: T0 + MIN,
        };
        expect(await repo.putRun(a, newer)).toBe("saved");
        expect(await repo.putRun(a, first)).toBe("stale");
        expect(await repo.putRun(a, newer)).toBe("stale");
        expect(await repo.listRuns(a, "2026-12-14", "2026-12-14")).toEqual([newer]);
      });

      it("keeps a deleted run deleted, whatever comes later or earlier (ADR 0040)", async () => {
        const { repo, newUser } = await setUp();
        const a = await newUser();
        const run = runFor(a, { updatedAt: T0 + 9 * MIN });
        await repo.putRun(a, run);
        // Deleted by a clock behind the alarm's: it still wins.
        const deleted: RoutineRun = {
          ...run,
          body: { kind: "wake", deleted: true },
          updatedAt: T0,
        };
        expect(await repo.putRun(a, deleted)).toBe("saved");
        expect(await repo.putRun(a, deleted)).toBe("stale");
        expect(await repo.putRun(a, { ...run, updatedAt: T0 + 60 * MIN })).toBe(
          "stale",
        );
        expect(await repo.listAllRuns(a)).toEqual([deleted]);
      });

      it("lists runs by day within the range, and never another user's", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        const r13 = runFor(a, { day: "2026-12-13" });
        const r14 = runFor(a, {
          day: "2026-12-14",
          body: {
            kind: "commitment",
            commitmentId: "gym",
            rangAt: T0,
            snoozedMinutes: 0,
            startedAt: T0,
            arrivedAt: T0 + 30 * MIN,
            skipped: false,
            tasks: [
              {
                taskId: "teeth",
                name: "Brush my teeth",
                plannedMinutes: 3,
                status: "done",
                startedAt: T0,
                at: T0 + 3 * MIN,
              },
            ],
          },
        });
        const r16 = runFor(a, { day: "2026-12-16" });
        for (const r of [r16, r13, r14]) await repo.putRun(a, r);
        await repo.putRun(b, runFor(b));
        expect(await repo.listRuns(a, "2026-12-13", "2026-12-14")).toEqual([r13, r14]);
        expect((await repo.listAllRuns(a)).map((r) => r.day)).toEqual([
          "2026-12-13",
          "2026-12-14",
          "2026-12-16",
        ]);
      });

      it("refuses another user's run id, and a run made out for someone else", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        const run = runFor(a);
        await repo.putRun(a, run);
        expect(await repo.putRun(b, { ...run, userId: b, updatedAt: T0 + MIN })).toBe(
          "taken",
        );
        expect(await repo.listRuns(a, "2026-12-14", "2026-12-14")).toEqual([run]);
        await expect(repo.putRun(a, runFor(b))).rejects.toBeInstanceOf(
          UserMismatchError,
        );
      });

      it("go with Delete account", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        await repo.putRoutines(a, DEFAULT_ROUTINES, T0);
        await repo.putRoutines(b, DEFAULT_ROUTINES, T0);
        await repo.putRun(a, runFor(a));
        const bRun = runFor(b);
        await repo.putRun(b, bRun);
        await repo.deleteAll(a);
        expect(await repo.getRoutines(a)).toBeNull();
        expect(await repo.listAllRuns(a)).toEqual([]);
        expect(await repo.getRoutines(b)).toEqual(DEFAULT_ROUTINES);
        expect(await repo.listAllRuns(b)).toEqual([bRun]);
      });
    });

    describe("one user can't see or change another's data (ADR 0013)", () => {
      it("hides every row of user A from user B", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        const entry = entryFor(a, { note: "A's lunch" });
        const photo = photoFor(a, entry.id);
        await repo.putEntry(a, entry);
        await repo.putPhoto(a, photo);
        await repo.closeDay(a, {
          userId: a,
          day: entry.day,
          closedAt: T0,
          closedBy: "bed",
        });
        await repo.putSettings(a, {
          userId: a,
          tz: "America/Toronto",
          dayCutoffMinutes: 300,
        });

        expect(await repo.getEntry(b, entry.id)).toBeNull();
        expect(await repo.listDay(b, entry.day)).toEqual([]);
        expect(await repo.listRange(b, "2026-01-01", "2026-12-31")).toEqual([]);
        expect(await repo.getPhoto(b, photo.id)).toBeNull();
        expect(await repo.listPhotos(b, entry.id)).toEqual([]);
        expect(await repo.getClosedDay(b, entry.day)).toBeNull();
        expect(await repo.getSettings(b)).toBeNull();
      });

      it("lists everything of a user's for Export, and deletes it all, leaving others' rows", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        const later = entryFor(a, { startedAt: T0 + 60 * MIN, day: "2026-12-14" });
        const first = entryFor(a, { day: "2026-12-13", startedAt: T0 - 24 * 60 * MIN });
        const other = entryFor(b);
        for (const e of [later, first]) await repo.putEntry(a, e);
        await repo.putEntry(b, other);
        const photos = [
          photoFor(a, later.id, { position: 1 }),
          photoFor(a, later.id, { position: 0 }),
          photoFor(a, first.id),
        ];
        for (const p of photos) await repo.putPhoto(a, p);
        const otherPhoto = photoFor(b, other.id);
        await repo.putPhoto(b, otherPhoto);
        const closed = {
          userId: a,
          day: "2026-12-13",
          closedAt: T0,
          closedBy: "bed" as const,
        };
        await repo.closeDay(a, closed);
        await repo.closeDay(b, { ...closed, userId: b });
        await repo.putSettings(a, {
          userId: a,
          tz: "America/Toronto",
          dayCutoffMinutes: 300,
        });
        await repo.putSettings(b, {
          userId: b,
          tz: "Europe/Paris",
          dayCutoffMinutes: 240,
        });

        expect(await repo.listAllEntries(a)).toEqual([first, later]);
        const listed = await repo.listAllPhotos(a);
        expect(listed).toHaveLength(3);
        expect(
          listed.filter((p) => p.entryId === later.id).map((p) => p.position),
        ).toEqual([0, 1]);
        expect(await repo.listClosedDays(a)).toEqual([closed]);

        await repo.deleteAll(a);

        expect(await repo.listAllEntries(a)).toEqual([]);
        expect(await repo.listAllPhotos(a)).toEqual([]);
        expect(await repo.listClosedDays(a)).toEqual([]);
        expect(await repo.getSettings(a)).toBeNull();
        expect(await repo.listAllEntries(b)).toEqual([other]);
        expect(await repo.listAllPhotos(b)).toEqual([otherPhoto]);
        expect(await repo.listClosedDays(b)).toHaveLength(1);
        expect(await repo.getSettings(b)).not.toBeNull();
      });

      it("doesn't let user B change user A's rows", async () => {
        const { repo, newUser } = await setUp();
        const [a, b] = [await newUser(), await newUser()];
        const entry = entryFor(a, { note: "A's lunch" });
        const photo = photoFor(a, entry.id);
        await repo.putEntry(a, entry);
        await repo.putPhoto(a, photo);

        // B reusing A's entry id is ignored, not stored over A's entry.
        expect(await repo.putEntry(b, { ...entry, userId: b, note: "B's" })).toEqual({
          created: false,
        });
        expect(await repo.getEntry(a, entry.id)).toEqual(entry);
        expect(await repo.getEntry(b, entry.id)).toBeNull();

        await expect(repo.putPhoto(b, photoFor(b, entry.id))).rejects.toBeInstanceOf(
          EntryNotFoundError,
        );
        expect(await repo.markPhotoUploaded(b, photo.id, T0)).toEqual({
          updated: false,
        });
        expect(await repo.listPhotos(a, entry.id)).toEqual([photo]);
      });
    });
  });
}
