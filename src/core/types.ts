// The records the day rules work on, shared by the phone, the Worker and the adapters
// (docs/architecture/overview.md, "Data model"). Only stored fields live here; names, gaps and
// windows are derived on each read by src/core/entry-rules.ts and never stored (ADR 0011, rule 9).

import type { DayKey } from "./local-time.ts";

/** One logged meal or snack: one or more photos taken together. */
export interface Entry {
  /** UUID made on the phone (ADR 0010). */
  id: string;
  userId: string;
  /** UTC ms of the entry's first photo. */
  startedAt: number;
  /** IANA time zone the entry was logged in, such as `America/Toronto`. */
  tz: string;
  /** The day the entry counts for, computed by `dayFor` at write time. */
  day: DayKey;
  note: string | null;
  /** UTC ms the Worker stored the entry. */
  createdAt: number;
}

export interface Photo {
  /** UUID made on the phone (ADR 0010). */
  id: string;
  entryId: string;
  /** UTC ms the photo was taken. */
  takenAt: number;
  /** Order within the entry, from 0. */
  position: number;
  r2Key: string;
  width: number;
  height: number;
  bytes: number;
  /** UTC ms R2 confirmed the bytes; null until then. */
  uploadedAt: number | null;
}

/** How a day was closed: Going to bed, or the midnight auto-close. */
export type ClosedBy = "bed" | "auto";

/** A closed day. A row exists only once the day is closed. */
export interface ClosedDay {
  userId: string;
  day: DayKey;
  /** UTC ms the day closed. */
  closedAt: number;
  closedBy: ClosedBy;
}

export interface Settings {
  userId: string;
  /** IANA time zone used when the phone sends none. */
  tz: string;
  /** Minutes after local midnight before which a log counts for the previous day. */
  dayCutoffMinutes: number;
}

/** 5 AM, the default cutoff (`day_cutoff_minutes` = 300). */
export const DEFAULT_DAY_CUTOFF_MINUTES = 300;
