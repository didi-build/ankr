// Export my data (ADR 0020): one user's whole log as a zip, streamed as it is built so neither a
// photo nor the archive is ever held whole in the Worker's memory.
//
//   README.txt                         what the files are
//   data.json                          account, settings, entries (with their photos' details),
//                                      closed days and passkey dates; no storage keys, no hashes
//   photos/{day}/{entry id}-{n}.jpg    each uploaded photo, n counting from 1 within its entry
//
// The rows are read first (they are small); then the files are written one after another, each
// photo piped from R2 while its checksum is worked out. Nothing here logs ids, keys or bytes.

import type { AuthStore, EntryRepo, PhotoStore } from "../core/ports.ts";
import type { Photo } from "../core/types.ts";
import {
  centralDirectory,
  crc32,
  dataDescriptor,
  dosDateTime,
  localHeader,
  type ZipEntry,
} from "../core/zip.ts";

export interface ExportDeps {
  repo: EntryRepo;
  photos: PhotoStore;
  store: AuthStore;
}

const README = `Your Ankr export

data.json   Everything Ankr keeps about you, as JSON: your account (email, when it was made, and
            the name Google gave), your settings, every entry with its time, time zone, day and
            note, the details of its photos, the days you closed, and when your passkeys were added and last used.
            Times are milliseconds since 1 January 1970 (UTC).
photos/     Every photo you uploaded, by day. Each file's name is its entry's id and its place in
            that entry, so it matches the "file" field in data.json.

Ankr stripped location and camera details from these photos before storing them.
`;

/** The file name the phone saves the export under, for the day of `now` (UTC). */
export function exportFileName(now: number): string {
  return `ankr-export-${new Date(now).toISOString().slice(0, 10)}.zip`;
}

/** Where a photo goes in the archive. */
export function photoPath(day: string, photo: Photo): string {
  return `photos/${day}/${photo.entryId}-${photo.position + 1}.jpg`;
}

/** The user's data as `data.json` holds it. Answers null when the user no longer exists. */
export async function exportData(deps: ExportDeps, userId: string, now: number) {
  const user = await deps.store.getUser(userId);
  if (!user) return null;
  const [entries, photos, closedDays, settings, alerts, passkeys, routines, runs] =
    await Promise.all([
      deps.repo.listAllEntries(userId),
      deps.repo.listAllPhotos(userId),
      deps.repo.listClosedDays(userId),
      deps.repo.getSettings(userId),
      deps.repo.getAlerts(userId),
      deps.store.listPasskeys(userId),
      deps.repo.getRoutines(userId),
      deps.repo.listAllRuns(userId),
    ]);
  const photosOf = new Map<string, Photo[]>();
  for (const photo of photos) {
    photosOf.set(photo.entryId, [...(photosOf.get(photo.entryId) ?? []), photo]);
  }
  const files: { path: string; photo: Photo }[] = [];
  const data = {
    exportedAt: now,
    account: {
      email: user.email,
      createdAt: user.createdAt,
      name: user.name,
    },
    settings: settings
      ? { tz: settings.tz, dayCutoffMinutes: settings.dayCutoffMinutes }
      : null,
    nudgeSettings: alerts,
    routines,
    routineRuns: runs.map(({ id, day, body, updatedAt }) => ({
      id,
      day,
      updatedAt,
      body,
    })),
    entries: entries.map((entry) => ({
      id: entry.id,
      startedAt: entry.startedAt,
      tz: entry.tz,
      day: entry.day,
      note: entry.note,
      createdAt: entry.createdAt,
      photos: (photosOf.get(entry.id) ?? []).map((photo) => {
        const path = photo.uploadedAt === null ? null : photoPath(entry.day, photo);
        if (path) files.push({ path, photo });
        return {
          id: photo.id,
          takenAt: photo.takenAt,
          position: photo.position,
          width: photo.width,
          height: photo.height,
          file: path,
        };
      }),
    })),
    closedDays: closedDays.map(({ day, closedAt, closedBy }) => ({
      day,
      closedAt,
      closedBy,
    })),
    passkeys: passkeys.map(({ createdAt, lastUsedAt, transports }) => ({
      createdAt,
      lastUsedAt,
      transports,
    })),
  };
  return { data, files };
}

/** The export as a zip stream, or null when the user no longer exists. */
export async function exportZip(
  deps: ExportDeps,
  userId: string,
  now: number,
): Promise<ReadableStream<Uint8Array> | null> {
  const found = await exportData(deps, userId, now);
  if (!found) return null;
  const { readable, writable } = new TransformStream<Uint8Array, Uint8Array>();
  void writeZip(writable.getWriter(), deps.photos, found, now);
  return readable;
}

async function writeZip(
  writer: WritableStreamDefaultWriter<Uint8Array>,
  photos: PhotoStore,
  { data, files }: NonNullable<Awaited<ReturnType<typeof exportData>>>,
  now: number,
): Promise<void> {
  const entries: ZipEntry[] = [];
  let offset = 0;
  const write = async (bytes: Uint8Array) => {
    await writer.write(bytes);
    offset += bytes.length;
  };
  /** Writes one file: header, bytes (from `chunks`), descriptor. */
  const addFile = async (
    name: string,
    at: number,
    chunks: AsyncIterable<Uint8Array>,
  ) => {
    const { time, date } = dosDateTime(at);
    const start = offset;
    await write(localHeader(name, time, date));
    let crc = 0;
    let size = 0;
    for await (const chunk of chunks) {
      crc = crc32(chunk, crc);
      size += chunk.length;
      await write(chunk);
    }
    await write(dataDescriptor(crc, size));
    entries.push({ name, crc, size, offset: start, time, date });
  };
  try {
    const encoder = new TextEncoder();
    await addFile("README.txt", now, once(encoder.encode(README)));
    await addFile(
      "data.json",
      now,
      once(encoder.encode(JSON.stringify(data, null, 2) + "\n")),
    );
    for (const { path, photo } of files) {
      const stored = await photos.get(photo.r2Key);
      // A row whose file has gone is left out; data.json still lists it.
      if (!stored) continue;
      await addFile(path, photo.takenAt, streamChunks(stored.body));
    }
    await write(centralDirectory(entries, offset));
    await writer.close();
  } catch (error) {
    // The download ends broken rather than looking complete. The error's name only (see api.ts).
    console.error("export: failed", error instanceof Error ? error.name : "unknown");
    await writer.abort(error).catch(() => undefined);
  }
}

async function* once(bytes: Uint8Array): AsyncIterable<Uint8Array> {
  yield bytes;
}

async function* streamChunks(
  stream: ReadableStream<Uint8Array>,
): AsyncIterable<Uint8Array> {
  const reader = stream.getReader();
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) return;
      yield value;
    }
  } finally {
    reader.releaseLock();
  }
}
