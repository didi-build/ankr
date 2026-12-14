// Request validation for the `/api` routes (ADR 0010, consequences). The Worker trusts only two
// things from the phone: ids, and each log's capture time with its time zone. Everything derived
// (the stored `day`, names, gaps) is computed here by src/core, never taken from the client.
//
// Each parser returns a clean value or throws `ApiError` (400) naming the field at fault.

import { isValidTimeZone, parseDayKey, type DayKey } from "../core/local-time.ts";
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
  if (
    typeof startedAt !== "number" ||
    !Number.isSafeInteger(startedAt) ||
    startedAt < EARLIEST_LOG_MS ||
    startedAt > now + CLOCK_SKEW_ALLOWED_MS
  ) {
    throw invalid("startedAt");
  }
  return { startedAt, tz: parseTimeZone(tz), note: parseNote(note) };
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
