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

// --- Sign-in (ADR 0012) ----------------------------------------------------------------------

/** A person who can sign in. v1 lets in only the `ALLOWED_EMAIL` account (ADR 0013). */
export interface User {
  /** UUID made by the Worker at the first Google sign-in. */
  id: string;
  /** Google's stable subject id for the account. */
  googleSub: string;
  /** The Google account's email, as Google last reported it. */
  email: string;
  createdAt: number;
  /** The Google account's name and photo address at the last Google sign-in, if any (ADR 0027). */
  name: string | null;
  pictureUrl: string | null;
}

/** A passkey's public half. The private key never leaves the phone. */
export interface Passkey {
  /** The credential id, base64url, as WebAuthn gives it. */
  credentialId: string;
  userId: string;
  /** The COSE public key, base64url. */
  publicKey: string;
  signCount: number;
  /** How the browser reaches the passkey (`internal`, `hybrid`, ...). */
  transports: string[];
  createdAt: number;
  lastUsedAt: number | null;
}

/** A signed-in session. Only a hash of the cookie value is stored. */
export interface Session {
  /** SHA-256 of the cookie value, hex. */
  idHash: string;
  userId: string;
  /** UTC ms after which the session no longer signs anyone in. */
  expiresAt: number;
  createdAt: number;
}
