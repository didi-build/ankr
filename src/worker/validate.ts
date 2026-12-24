// Request validation for the `/api` routes (ADR 0010, consequences). The Worker trusts only two
// things from the phone: ids, and each log's capture time with its time zone (and, for a photo,
// its bytes, which src/core/jpeg.ts checks and cleans). Everything derived
// (the stored `day`, names, gaps) is computed here by src/core, never taken from the client.
//
// Each parser returns a clean value or throws `ApiError` (400) naming the field at fault.

import { alertsFrom, validTiming, type AlertSettings } from "../core/alerts.ts";
import { isValidTimeZone, parseDayKey, type DayKey } from "../core/local-time.ts";
import {
  parseRoutines,
  parseRunBody,
  type RunBody,
  type Routines,
} from "../core/routines.ts";
import { ApiError, invalid } from "./http.ts";

/**
 * A phone-made id: a UUID as `crypto.randomUUID()` writes it, lowercase. Uppercase is refused so the
 * same id can't be sent in two spellings and stored twice.
 */
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

export function parseId(value: string, field = "id"): string {
  if (!UUID.test(value)) throw invalid(field);
  return value;
}

export function parseDay(value: string | null, field = "day"): DayKey {
  if (value === null) throw invalid(field);
  try {
    parseDayKey(value);
  } catch {
    throw invalid(field);
  }
  return value;
}

export function parseTimeZone(value: unknown, field = "tz"): string {
  if (typeof value !== "string" || value.length > 64 || !isValidTimeZone(value)) {
    throw invalid(field);
  }
  return value;
}

/** The longest note kept with an entry, in characters. */
export const NOTE_MAX_LENGTH = 1000;

/** Logs from before this are refused as a broken phone clock (2020-01-01, UTC). */
const EARLIEST_LOG_MS = Date.UTC(2020, 0, 1);
/** How far ahead of the Worker's clock a phone's clock may run. */
export const CLOCK_SKEW_ALLOWED_MS = 60 * 60_000;

/** The latest cutoff Settings allows: noon. A later cutoff would move lunch to the previous day. */
export const DAY_CUTOFF_MAX_MINUTES = 12 * 60;

/** Reads a JSON object body; anything else is a 400. */
export async function readJsonObject(
  request: Request,
): Promise<Record<string, unknown>> {
  let body: unknown;
  try {
    body = await request.json();
  } catch {
    throw new ApiError(400, "invalid_json");
  }
  if (typeof body !== "object" || body === null || Array.isArray(body)) {
    throw new ApiError(400, "invalid_json");
  }
  return body as Record<string, unknown>;
}

export interface EntryInput {
  startedAt: number;
  tz: string;
  note: string | null;
}

/** The body of `PUT /api/entries/{id}`: `{ startedAt, tz, note? }`. `now` bounds `startedAt`. */
export function parseEntryInput(
  body: Record<string, unknown>,
  now: number,
): EntryInput {
  const { startedAt, tz, note } = body;
  return {
    startedAt: parseLogTime(startedAt, now, "startedAt"),
    tz: parseTimeZone(tz),
    note: parseNote(note),
  };
}

/**
 * A capture time from the phone, in UTC ms: a whole number from 2020 on, at most
 * `CLOCK_SKEW_ALLOWED_MS` ahead of `now`. A string of digits (from a query) is read as a number.
 */
export function parseLogTime(value: unknown, now: number, field: string): number {
  const time =
    typeof value === "string" && /^\d{1,16}$/.test(value) ? Number(value) : value;
  if (
    typeof time !== "number" ||
    !Number.isSafeInteger(time) ||
    time < EARLIEST_LOG_MS ||
    time > now + CLOCK_SKEW_ALLOWED_MS
  ) {
    throw invalid(field);
  }
  return time;
}

/** The largest photo upload accepted, in bytes. The phone sends about 300 KB (ADR 0009, rule 6). */
export const MAX_PHOTO_BYTES = 4 * 1024 * 1024;

/** The only photo type stored: the phone re-encodes every photo as JPEG. */
export const PHOTO_CONTENT_TYPE = "image/jpeg";

/**
 * The body of `PUT /api/entries/{id}/photos/{photoId}`: the photo's bytes, sent as `image/jpeg`.
 * 415 for another type, 413 past `MAX_PHOTO_BYTES`, 400 (`photo`) when empty. Whether the bytes
 * are a usable JPEG is checked by `cleanJpeg` (src/core/jpeg.ts).
 */
export async function readPhotoBody(request: Request): Promise<Uint8Array> {
  const type = request.headers.get("content-type")?.split(";")[0]?.trim().toLowerCase();
  if (type !== PHOTO_CONTENT_TYPE) throw new ApiError(415, "unsupported_media_type");
  const declared = Number(request.headers.get("content-length") ?? 0);
  if (declared > MAX_PHOTO_BYTES) throw new ApiError(413, "photo_too_large");
  const bytes = new Uint8Array(await request.arrayBuffer());
  if (bytes.length > MAX_PHOTO_BYTES) throw new ApiError(413, "photo_too_large");
  if (bytes.length === 0) throw invalid("photo");
  return bytes;
}

/** The body of `PUT /api/entries/{id}/note`: `{ note }`; null or blank takes the note away. */
export function parseNoteInput(body: Record<string, unknown>): string | null {
  if (body.note === undefined) throw invalid("note");
  return parseNote(body.note);
}

function parseNote(value: unknown): string | null {
  if (value === undefined || value === null) return null;
  if (typeof value !== "string" || value.length > NOTE_MAX_LENGTH)
    throw invalid("note");
  const trimmed = value.trim();
  return trimmed === "" ? null : trimmed;
}

export interface SettingsInput {
  tz: string;
  dayCutoffMinutes: number;
}

/** The body of `PUT /api/settings`: `{ tz, dayCutoffMinutes }`. */
export function parseSettingsInput(body: Record<string, unknown>): SettingsInput {
  const { tz, dayCutoffMinutes } = body;
  if (
    typeof dayCutoffMinutes !== "number" ||
    !Number.isInteger(dayCutoffMinutes) ||
    dayCutoffMinutes < 0 ||
    dayCutoffMinutes > DAY_CUTOFF_MAX_MINUTES
  ) {
    throw invalid("dayCutoffMinutes");
  }
  return { tz: parseTimeZone(tz), dayCutoffMinutes };
}

/**
 * The body of `PUT /api/alerts`: the whole `AlertSettings` (ADR 0027). Every field must be there
 * with the right type (`notifications.on` may come too and is ignored: it is bar or pop-up), and
 * the timings must make sense (`validTiming`).
 */
export function parseAlertsInput(body: Record<string, unknown>): AlertSettings {
  const shape: Record<string, unknown> = {
    nudgesOn: "boolean",
    nudgeAfterMinutes: "number",
    softReminderMinutes: "number",
    stopAtMinutes: "number",
    snoozeMinutes: "number",
  };
  for (const [field, type] of Object.entries(shape)) {
    if (typeof body[field] !== type) throw invalid(field);
  }
  const groups = {
    notifications: ["bar", "pinned", "popup", "sound", "vibrate"],
    alarms: ["on", "sound", "vibrate", "louder"],
  } as const;
  for (const [group, fields] of Object.entries(groups)) {
    const value = body[group];
    if (typeof value !== "object" || value === null) throw invalid(group);
    for (const field of fields) {
      if (typeof (value as Record<string, unknown>)[field] !== "boolean") {
        throw invalid(`${group}.${field}`);
      }
    }
  }
  const alerts = alertsFrom(body);
  if (!validTiming(alerts)) throw invalid("timing");
  return alerts;
}

/** `PUT /api/routines`: the whole wake alarm and commitments, strictly (src/core/routines.ts). */
export function parseRoutinesInput(body: Record<string, unknown>): Routines {
  const routines = parseRoutines(body);
  if (!routines) throw invalid("routines");
  return routines;
}

/**
 * `PUT /api/runs/{id}`: `{ day, updatedAt, body }`. The day is the phone's local day of the alarm
 * (the phone decides it: a run belongs to the morning it rang); `updatedAt` is the phone's clock.
 */
export function parseRunInput(body: Record<string, unknown>): {
  day: DayKey;
  updatedAt: number;
  body: RunBody;
} {
  const day = parseDay(typeof body.day === "string" ? body.day : null);
  const updatedAt = body.updatedAt;
  if (typeof updatedAt !== "number" || !Number.isInteger(updatedAt) || updatedAt < 0) {
    throw invalid("updatedAt");
  }
  const run = parseRunBody(body.body);
  if (!run) throw invalid("body");
  return { day, updatedAt, body: run };
}
