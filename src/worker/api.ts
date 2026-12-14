// The Worker's data routes under `/api` (docs/architecture/overview.md, "Inbound: the API"):
// entries, days and settings, without photos (ticket 5; photos come in ticket 7).
//
//   PUT  /api/entries/{id}        create an entry; the same id again is the same entry (ADR 0010)
//   GET  /api/days/{day}          one day's entries with names, gaps and night logs (ADR 0011)
//   GET  /api/days?from=&to=      the days in a range that have entries, each as above
//   POST /api/days/{day}/close    Going to bed; a day already closed keeps its first close
//   GET  /api/settings            time zone and cutoff (`tz` is null until the phone sets it)
//   PUT  /api/settings            replace them
//
// Handlers depend only on ports (`EntryRepo`, `Clock`) and an `Authenticator`; src/worker/index.ts
// wires them to D1 and the session cookie. Each request goes: match the route, check the method (405),
// find the user (401), validate (400), then act. Unknown paths answer 404 before any auth check.
//
// Names, gaps, the stored `day` and "during the night" all come from src/core, never from the
// client. Nothing here logs request data.

import { dayFor, goToBed } from "../core/day-rules.ts";
import { describeDay } from "../core/entry-rules.ts";
import { addDays, toDayKey, type DayKey } from "../core/local-time.ts";
import type { Clock, EntryRepo } from "../core/ports.ts";
import {
  DEFAULT_DAY_CUTOFF_MINUTES,
  type ClosedDay,
  type Entry,
  type Settings,
} from "../core/types.ts";
import type { Authenticator } from "./auth.ts";
import { ApiError, invalid, json } from "./http.ts";
import {
  parseDay,
  parseEntryInput,
  parseId,
  parseSettingsInput,
  readJsonObject,
} from "./validate.ts";

export interface ApiDeps {
  repo: EntryRepo;
  clock: Clock;
  auth: Authenticator;
}

/** The longest range `GET /api/days` answers, in days (about a quarter). */
export const MAX_RANGE_DAYS = 92;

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
  { path: ["entries", "*"], methods: { PUT: putEntry } },
  { path: ["days"], methods: { GET: getDayRange } },
  { path: ["days", "*"], methods: { GET: getDay } },
  { path: ["days", "*", "close"], methods: { POST: closeDay } },
  { path: ["settings"], methods: { GET: getSettings, PUT: putSettings } },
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
 * was already stored for the caller (a retry; the body is not compared, since PUT is create-once
 * in v1), 409 when the id belongs to someone else.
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

// --- Days ------------------------------------------------------------------------------------

/** `GET /api/days/{day}`: the day's entries oldest first, each with name, gap and night flag. */
async function getDay({ params, userId, repo }: Call): Promise<Response> {
  const day = parseDay(params[0]!);
  const [entries, closed, settings] = await Promise.all([
    repo.listDay(userId, day),
    repo.getClosedDay(userId, day),
    settingsOrDefault(repo, userId),
  ]);
  return json(dayView(day, entries, closed, settings.dayCutoffMinutes));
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
  const byDay = new Map<DayKey, Entry[]>();
  for (const entry of entries) {
    byDay.set(entry.day, [...(byDay.get(entry.day) ?? []), entry]);
  }
  const days = await Promise.all(
    [...byDay.keys()].sort().map(async (day) => {
      const closed = await repo.getClosedDay(userId, day);
      return dayView(day, byDay.get(day)!, closed, settings.dayCutoffMinutes);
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
  const settings = await repo.getSettings(userId);
  return json(
    settings
      ? settingsView(settings)
      : { tz: null, dayCutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES },
  );
}

/** `PUT /api/settings`: replaces the settings. Entries already stored keep their day (ADR 0011). */
async function putSettings({ request, userId, repo }: Call): Promise<Response> {
  const input = parseSettingsInput(await readJsonObject(request));
  const settings: Settings = { userId, ...input };
  await repo.putSettings(userId, settings);
  return json(settingsView(settings));
}

async function settingsOrDefault(
  repo: EntryRepo,
  userId: string,
): Promise<Pick<Settings, "dayCutoffMinutes">> {
  return (
    (await repo.getSettings(userId)) ?? { dayCutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES }
  );
}

// --- Views: what the phone receives (never `userId`) -----------------------------------------

function entryView(entry: Entry) {
  const { id, startedAt, tz, day, note, createdAt } = entry;
  return { id, startedAt, tz, day, note, createdAt };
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
    })),
  };
}
