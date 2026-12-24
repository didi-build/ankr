// The Worker's data routes under `/api` (docs/architecture/overview.md, "Inbound: the API"):
// entries, photos, days and settings (tickets 5 and 7).
//
//   PUT  /api/entries/{id}        create an entry; the same id again is the same entry (ADR 0010)
//   DELETE /api/entries/{id}      delete an entry and its photos; a missing one is fine (ADR 0040)
//   PUT  /api/entries/{id}/note   replace an entry's note (ADR 0040)
//   PUT  /api/entries/{id}/photos/{photoId}
//                                 upload one photo (JPEG bytes, `?takenAt=`); idempotent (ADR 0009)
//   GET  /api/photos/{photoId}    the photo's file, after the ownership check, cached privately
//   GET  /api/days/{day}          one day's entries with names, gaps, night logs and photos
//   GET  /api/days?from=&to=      the days in a range that have entries, each as above
//   POST /api/days/{day}/close    Going to bed; a day already closed keeps its first close
//   GET  /api/settings            time zone and cutoff (`tz` is null until the phone sets it),
//                                 and `alerts`, the nudge settings (ADR 0027)
//   PUT  /api/settings            replace the time zone and cutoff
//   PUT  /api/alerts              replace the nudge settings (src/core/alerts.ts); answers them
//   GET  /api/routines            the wake alarm and time commitments (ADR 0031)
//   PUT  /api/routines            replace them (src/core/routines.ts); answers them
//   PUT  /api/runs/{id}           store one alarm's run; a newer `updatedAt` replaces an older one,
//                                 and a deleted one stays deleted (ADR 0040)
//   GET  /api/runs?from=&to=      the runs in a range of days
//
// Handlers depend only on ports (`EntryRepo`, `PhotoStore`, `Clock`) and an `Authenticator`;
// src/worker/index.ts wires them to D1, R2 and the session cookie. Each request goes: match the route, check the method (405),
// find the user (401), validate (400), then act. Unknown paths answer 404 before any auth check.
//
// Names, gaps, the stored `day` and "during the night" all come from src/core, never from the
// client, and so do a photo's width, height, size and position. Nothing here logs request data,
// photo bytes or storage keys.

import { alertsView, DEFAULT_ALERTS } from "../core/alerts.ts";
import { dayFor, goToBed } from "../core/day-rules.ts";
import { describeDay } from "../core/entry-rules.ts";
import { DEFAULT_ROUTINES, type RoutineRun } from "../core/routines.ts";
import { cleanJpeg, NotAJpegError, type CleanJpeg } from "../core/jpeg.ts";
import { addDays, toDayKey, type DayKey } from "../core/local-time.ts";
import {
  entryPrefix,
  photoKey,
  type Clock,
  type EntryRepo,
  type PhotoStore,
} from "../core/ports.ts";
import {
  DEFAULT_DAY_CUTOFF_MINUTES,
  type ClosedDay,
  type Entry,
  type Photo,
  type Settings,
} from "../core/types.ts";
import type { Authenticator } from "./auth.ts";
import { ApiError, invalid, json } from "./http.ts";
import {
  parseDay,
  parseEntryInput,
  parseId,
  parseAlertsInput,
  parseLogTime,
  parseNoteInput,
  parseRoutinesInput,
  parseRunInput,
  parseSettingsInput,
  PHOTO_CONTENT_TYPE,
  readJsonObject,
  readPhotoBody,
} from "./validate.ts";

export interface ApiDeps {
  repo: EntryRepo;
  photos: PhotoStore;
  clock: Clock;
  auth: Authenticator;
}

/** The longest range `GET /api/days` answers, in days (about a quarter). */
export const MAX_RANGE_DAYS = 92;

/**
 * How a photo's file is cached: by the phone only (`private`, never by Cloudflare or a proxy), for
 * a year, since a photo id's bytes never change once uploaded (create-once PUT, ADR 0010).
 */
export const PHOTO_CACHE_CONTROL = "private, max-age=31536000, immutable";

/** What a handler is given: the request, the caller, the path's parameters and the deps. */
interface Call extends ApiDeps {
  request: Request;
  url: URL;
  userId: string;
  params: string[];
}

type Handler = (call: Call) => Promise<Response>;

/** A route: path segments after `/api/`, where `*` matches one segment, and a handler per method. */
interface Route {
  path: string[];
  methods: Partial<Record<string, Handler>>;
}

const ROUTES: Route[] = [
  { path: ["entries", "*"], methods: { PUT: putEntry, DELETE: deleteEntry } },
  { path: ["entries", "*", "note"], methods: { PUT: putNote } },
  { path: ["entries", "*", "photos", "*"], methods: { PUT: putPhoto } },
  { path: ["photos", "*"], methods: { GET: getPhoto } },
  { path: ["days"], methods: { GET: getDayRange } },
  { path: ["days", "*"], methods: { GET: getDay } },
  { path: ["days", "*", "close"], methods: { POST: closeDay } },
  { path: ["settings"], methods: { GET: getSettings, PUT: putSettings } },
  { path: ["alerts"], methods: { PUT: putAlerts } },
  { path: ["routines"], methods: { GET: getRoutines, PUT: putRoutines } },
  { path: ["runs"], methods: { GET: listRuns } },
  { path: ["runs", "*"], methods: { PUT: putRun } },
];

/** Builds the `/api` handler. It answers every path under `/api/` except `/api/health`. */
export function createApi(deps: ApiDeps): (request: Request) => Promise<Response> {
  return async (request) => {
    try {
      return await route(request, deps);
    } catch (error) {
      if (error instanceof ApiError) return error.toResponse();
      // The error's name only: a message could quote stored data.
      console.error(
        "api: unexpected error",
        error instanceof Error ? error.name : "unknown",
      );
      return json({ error: "internal" }, 500);
    }
  };
}

async function route(request: Request, deps: ApiDeps): Promise<Response> {
  const url = new URL(request.url);
  const segments = url.pathname.replace(/^\/api\//, "").split("/");
  for (const { path, methods } of ROUTES) {
    const params = matchPath(path, segments);
    if (!params) continue;
    const handler = methods[request.method];
    if (!handler) {
      throw new ApiError(405, "method_not_allowed", {
        headers: { allow: Object.keys(methods).join(", ") },
      });
    }
    const userId = await deps.auth.userIdFor(request);
    if (!userId) throw new ApiError(401, "unauthorized");
    return handler({ ...deps, request, url, userId, params });
  }
  throw new ApiError(404, "not_found");
}

/** The `*` segments when `segments` fit `path`, otherwise null. Empty segments never match. */
function matchPath(path: string[], segments: string[]): string[] | null {
  if (path.length !== segments.length) return null;
  const params: string[] = [];
  for (const [index, part] of path.entries()) {
    const segment = segments[index]!;
    if (part === "*") {
      if (segment === "") return null;
      params.push(safeDecode(segment));
    } else if (part !== segment) {
      return null;
    }
  }
  return params;
}

/** A path segment decoded; a malformed escape stays as it is and fails validation later. */
function safeDecode(segment: string): string {
  try {
    return decodeURIComponent(segment);
  } catch {
    return segment;
  }
}

// --- Entries ---------------------------------------------------------------------------------

/**
 * `PUT /api/entries/{id}`: 201 with the entry when it is new, 200 with the stored entry when this id
 * was already stored for the caller (a retry; the body is not compared, since PUT is
 * create-once), 409 when the id belongs to someone else.
 */
async function putEntry({
  request,
  params,
  userId,
  repo,
  clock,
}: Call): Promise<Response> {
  const id = parseId(params[0]!);
  const now = clock.now();
  const input = parseEntryInput(await readJsonObject(request), now);
  const { dayCutoffMinutes } = await settingsOrDefault(repo, userId);
  const entry: Entry = {
    id,
    userId,
    startedAt: input.startedAt,
    tz: input.tz,
    day: dayFor(input.startedAt, input.tz, dayCutoffMinutes),
    note: input.note,
    createdAt: now,
  };
  const { created } = await repo.putEntry(userId, entry);
  if (created) return json(entryView(entry), 201);
  const stored = await repo.getEntry(userId, id);
  if (!stored) throw new ApiError(409, "id_taken", { field: "id" });
  return json(entryView(stored), 200);
}

/** `PUT /api/entries/{id}/note`: replaces the note and answers the entry; 404 when not the caller's. */
async function putNote({ request, params, userId, repo }: Call): Promise<Response> {
  const id = parseId(params[0]!);
  const note = parseNoteInput(await readJsonObject(request));
  const { updated } = await repo.setNote(userId, id, note);
  const entry = updated ? await repo.getEntry(userId, id) : null;
  if (!entry) throw new ApiError(404, "entry_not_found");
  return json(entryView(entry));
}

/**
 * `DELETE /api/entries/{id}`: removes the entry, its photo records and their files for good. The
 * files go first, so a retry after a failure in between still finds the entry and finishes. 204
 * whether or not the caller had such an entry, so a retry changes nothing and the answer never
 * tells whether another user's exists.
 */
async function deleteEntry({ params, userId, repo, photos }: Call): Promise<Response> {
  const id = parseId(params[0]!);
  await photos.deleteUnder(entryPrefix(userId, id));
  await repo.deleteEntry(userId, id);
  return new Response(null, { status: 204 });
}

// --- Photos ----------------------------------------------------------------------------------

/**
 * `PUT /api/entries/{id}/photos/{photoId}?takenAt=`: stores one photo of one of the caller's
 * entries. The body is the JPEG (`image/jpeg`); the Worker strips its metadata again and reads its
 * size from it (src/core/jpeg.ts). The photo's row is written first (claiming the id), then the
 * file goes to R2, then `uploaded_at` is set (ADR 0009, consequences), so a retry after any step
 * finishes the upload.
 *
 * 201 with the photo when the id is new; 200 when it was already stored for this entry (a finished
 * upload answers at once, without reading the body); 404 when the entry is not the caller's; 409
 * when the photo id belongs to another entry or another user.
 */
async function putPhoto({
  request,
  url,
  params,
  userId,
  repo,
  photos,
  clock,
}: Call): Promise<Response> {
  const entryId = parseId(params[0]!, "entryId");
  const photoId = parseId(params[1]!, "photoId");
  const takenAt = parseLogTime(url.searchParams.get("takenAt"), clock.now(), "takenAt");

  const existing = await repo.getPhoto(userId, photoId);
  if (existing && existing.entryId !== entryId) {
    throw new ApiError(409, "id_taken", { field: "photoId" });
  }
  if (existing?.uploadedAt != null) return json(photoView(existing), 200);
  if (!existing && !(await repo.getEntry(userId, entryId))) {
    throw new ApiError(404, "entry_not_found");
  }

  const jpeg = readJpeg(await readPhotoBody(request));
  let photo = existing;
  let created = false;
  if (!photo) {
    // Photos arrive in order (ADR 0010, rule 4), so the next position is the count so far.
    const position = (await repo.listPhotos(userId, entryId)).length;
    const fresh: Photo = {
      id: photoId,
      entryId,
      takenAt,
      position,
      r2Key: photoKey(userId, entryId, photoId),
      width: jpeg.width,
      height: jpeg.height,
      bytes: jpeg.bytes.length,
      uploadedAt: null,
    };
    ({ created } = await repo.putPhoto(userId, fresh));
    photo = created ? fresh : await repo.getPhoto(userId, photoId);
    // Not created and not ours: the id belongs to another user (ids are global, ADR 0010).
    if (!photo || photo.entryId !== entryId) {
      throw new ApiError(409, "id_taken", { field: "photoId" });
    }
  }

  await photos.put(photo.r2Key, jpeg.bytes, PHOTO_CONTENT_TYPE);
  const now = clock.now();
  await repo.markPhotoUploaded(userId, photoId, now);
  return json(
    photoView({ ...photo, uploadedAt: photo.uploadedAt ?? now }),
    created ? 201 : 200,
  );
}

/** The cleaned JPEG, or 400 (`photo`) when the bytes are not a usable JPEG. */
function readJpeg(bytes: Uint8Array): CleanJpeg {
  try {
    return cleanJpeg(bytes);
  } catch (error) {
    if (error instanceof NotAJpegError) throw invalid("photo");
    throw error;
  }
}

/**
 * `GET /api/photos/{photoId}`: streams the photo's file from R2. 404 when the photo is not the
 * caller's, is not uploaded yet, or its file is missing; the three look the same, so the answer
 * never tells whether another user's photo exists.
 */
async function getPhoto({ params, userId, repo, photos }: Call): Promise<Response> {
  const photoId = parseId(params[0]!, "photoId");
  const photo = await repo.getPhoto(userId, photoId);
  if (!photo || photo.uploadedAt === null) throw new ApiError(404, "not_found");
  const file = await photos.get(photo.r2Key);
  if (!file) throw new ApiError(404, "not_found");
  return new Response(file.body, {
    status: 200,
    headers: {
      "content-type": file.contentType,
      "content-length": String(file.size),
      "cache-control": PHOTO_CACHE_CONTROL,
      "x-content-type-options": "nosniff",
    },
  });
}

// --- Days ------------------------------------------------------------------------------------

/** `GET /api/days/{day}`: the day's entries oldest first, each with name, gap and night flag. */
async function getDay({ params, userId, repo }: Call): Promise<Response> {
  const day = parseDay(params[0]!);
  const [entries, closed, settings] = await Promise.all([
    repo.listDay(userId, day),
    repo.getClosedDay(userId, day),
    settingsOrDefault(repo, userId),
  ]);
  const photosOf = await photosByEntry(repo, userId, entries);
  return json(dayView(day, entries, photosOf, closed, settings.dayCutoffMinutes));
}

/**
 * `GET /api/days?from=&to=`: each day from `from` to `to` (inclusive, at most `MAX_RANGE_DAYS`)
 * that has entries, oldest first, in the same shape as `GET /api/days/{day}`.
 */
async function getDayRange({ url, userId, repo }: Call): Promise<Response> {
  const from = parseDay(url.searchParams.get("from"), "from");
  const to = parseDay(url.searchParams.get("to"), "to");
  if (to < from || to > addDays(from, MAX_RANGE_DAYS - 1)) throw invalid("to");
  const [entries, settings] = await Promise.all([
    repo.listRange(userId, from, to),
    settingsOrDefault(repo, userId),
  ]);
  const photosOf = await photosByEntry(repo, userId, entries);
  const byDay = new Map<DayKey, Entry[]>();
  for (const entry of entries) {
    byDay.set(entry.day, [...(byDay.get(entry.day) ?? []), entry]);
  }
  const days = await Promise.all(
    [...byDay.keys()].sort().map(async (day) => {
      const closed = await repo.getClosedDay(userId, day);
      return dayView(day, byDay.get(day)!, photosOf, closed, settings.dayCutoffMinutes);
    }),
  );
  return json({ from, to, days });
}

/**
 * `POST /api/days/{day}/close` (Going to bed): closes the day now and answers the close. A day that
 * is already closed keeps its first close, so a retried tap changes nothing. A day after tomorrow
 * in UTC (later than any time zone's today) is refused.
 */
async function closeDay({ params, userId, repo, clock }: Call): Promise<Response> {
  const day = parseDay(params[0]!);
  const now = clock.now();
  const utc = new Date(now);
  const latest = addDays(
    toDayKey(utc.getUTCFullYear(), utc.getUTCMonth() + 1, utc.getUTCDate()),
    1,
  );
  if (day > latest) throw invalid("day");
  const closed = await repo.closeDay(userId, goToBed(userId, day, clock));
  return json(closedView(closed));
}

// --- Settings --------------------------------------------------------------------------------

/** `GET /api/settings`: the stored settings, or `tz: null` and the default cutoff if none yet. */
async function getSettings({ userId, repo }: Call): Promise<Response> {
  const [settings, alerts] = await Promise.all([
    repo.getSettings(userId),
    repo.getAlerts(userId),
  ]);
  return json({
    ...(settings
      ? settingsView(settings)
      : { tz: null, dayCutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES }),
    alerts: alertsView(alerts ?? DEFAULT_ALERTS),
  });
}

/** `PUT /api/alerts`: replaces the nudge settings. The Android app reads them with its next list. */
async function putAlerts({ request, userId, repo, clock }: Call): Promise<Response> {
  const alerts = parseAlertsInput(await readJsonObject(request));
  await repo.putAlerts(userId, alerts, clock.now());
  return json(alertsView(alerts));
}

/** `PUT /api/settings`: replaces the settings. Entries already stored keep their day (ADR 0011). */
async function putSettings({ request, userId, repo }: Call): Promise<Response> {
  const input = parseSettingsInput(await readJsonObject(request));
  const settings: Settings = { userId, ...input };
  await repo.putSettings(userId, settings);
  return json(settingsView(settings));
}

/** Each entry's photos in position order. */
async function photosByEntry(
  repo: EntryRepo,
  userId: string,
  entries: Entry[],
): Promise<Map<string, Photo[]>> {
  const lists = await Promise.all(
    entries.map(
      async (entry) => [entry.id, await repo.listPhotos(userId, entry.id)] as const,
    ),
  );
  return new Map(lists);
}

async function settingsOrDefault(
  repo: EntryRepo,
  userId: string,
): Promise<Pick<Settings, "dayCutoffMinutes">> {
  return (
    (await repo.getSettings(userId)) ?? { dayCutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES }
  );
}

// --- Views: what the phone receives (never `userId` or a storage key) ------------------------

function entryView(entry: Entry) {
  const { id, startedAt, tz, day, note, createdAt } = entry;
  return { id, startedAt, tz, day, note, createdAt };
}

/**
 * A photo as the phone sees it. `url` is where to load it from, and null until the file is
 * uploaded (the screens show a placeholder until then, ADR 0009).
 */
function photoView(photo: Photo) {
  const { id, entryId, takenAt, position, width, height, uploadedAt } = photo;
  return {
    id,
    entryId,
    takenAt,
    position,
    width,
    height,
    uploadedAt,
    url: uploadedAt === null ? null : `/api/photos/${id}`,
  };
}

function closedView(closed: ClosedDay) {
  const { day, closedAt, closedBy } = closed;
  return { day, closedAt, closedBy };
}

function settingsView(settings: Settings) {
  const { tz, dayCutoffMinutes } = settings;
  return { tz, dayCutoffMinutes };
}

function dayView(
  day: DayKey,
  entries: Entry[],
  photosOf: Map<string, Photo[]>,
  closed: ClosedDay | null,
  cutoffMinutes: number,
) {
  return {
    day,
    closed: closed ? { closedAt: closed.closedAt, closedBy: closed.closedBy } : null,
    entries: describeDay(entries, closed, cutoffMinutes).map((item) => ({
      ...entryView(item.entry),
      name: item.name,
      gapMs: item.gapMs,
      duringTheNight: item.duringTheNight,
      photos: (photosOf.get(item.entry.id) ?? []).map(photoView),
    })),
  };
}

// --- Routines (ADR 0031) -------------------------------------------------------------------

/** `GET /api/routines`: the wake alarm and commitments, or the defaults when never set. */
async function getRoutines({ userId, repo }: Call): Promise<Response> {
  return json((await repo.getRoutines(userId)) ?? DEFAULT_ROUTINES);
}

/** `PUT /api/routines`: replaces them all; answers what was stored. */
async function putRoutines({ request, userId, repo, clock }: Call): Promise<Response> {
  const routines = parseRoutinesInput(await readJsonObject(request));
  await repo.putRoutines(userId, routines, clock.now());
  return json(routines);
}

/**
 * `PUT /api/runs/{id}`: stores one alarm's run. A retry, or an older copy arriving late, changes
 * nothing and still answers 200 with `stored: false`; 409 when the id is another user's. Deleting
 * one is a run too (`DeletedRun`), so it goes through here and any later copy changes nothing.
 */
async function putRun({ request, params, userId, repo }: Call): Promise<Response> {
  const id = parseId(params[0]!);
  const input = parseRunInput(await readJsonObject(request));
  const run: RoutineRun = { id, userId, ...input };
  const result = await repo.putRun(userId, run);
  if (result === "taken") throw new ApiError(409, "id_taken", { field: "id" });
  return json({ id, stored: result === "saved" });
}

/** `GET /api/runs?from=&to=`: the runs of the days in the range, by day. */
async function listRuns({ url, userId, repo }: Call): Promise<Response> {
  const from = parseDay(url.searchParams.get("from"), "from");
  const to = parseDay(url.searchParams.get("to"), "to");
  if (to < from || to > addDays(from, MAX_RANGE_DAYS - 1)) throw invalid("to");
  const runs = await repo.listRuns(userId, from, to);
  return json({
    from,
    to,
    runs: runs.map(({ id, day, body, updatedAt }) => ({ id, day, updatedAt, body })),
  });
}
