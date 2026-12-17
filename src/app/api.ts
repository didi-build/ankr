// The phone's client for the Worker's routes (src/worker/api.ts and src/worker/auth-routes.ts).
// Typed answers, and one rule: a 401 throws `SignedOutError` so the app can send the person to
// sign in. `fetch` is injected so the pages can be tested with a fake transport. The offline
// queue (ticket 9) will sit in front of the two `PUT`s.

import type { AlertSettings, AlertsView } from "../core/alerts.ts";
import type { ClosedBy } from "../core/types.ts";
import type { EntryName } from "../core/entry-rules.ts";
import type { DayKey } from "../core/local-time.ts";

/** A photo as the Worker shows it. `url` is null until its file is uploaded. */
export interface PhotoView {
  id: string;
  entryId: string;
  takenAt: number;
  position: number;
  width: number;
  height: number;
  uploadedAt: number | null;
  url: string | null;
}

/** An entry in a day, with what src/core derived for it. */
export interface DayEntryView {
  id: string;
  startedAt: number;
  tz: string;
  day: DayKey;
  note: string | null;
  createdAt: number;
  name: EntryName;
  gapMs: number | null;
  duringTheNight: boolean;
  photos: PhotoView[];
}

export interface DayView {
  day: DayKey;
  closed: { closedAt: number; closedBy: ClosedBy } | null;
  entries: DayEntryView[];
}

export interface SettingsView {
  tz: string | null;
  dayCutoffMinutes: number;
  /** Settings › My rhythm's nudge settings (ADR 0027). */
  alerts: AlertsView;
}

/** Who is signed in, for the Account sheet (ADR 0027). Name and photo are Google's, if any. */
export interface AccountView {
  email: string;
  name: string | null;
  pictureUrl: string | null;
}

export interface SessionView {
  signedIn: boolean;
  hasPasskey: boolean;
}

/** The session ended or never started: sign in again. */
export class SignedOutError extends Error {
  constructor() {
    super("signed out");
    this.name = "SignedOutError";
  }
}

/** Any other answer that is not 2xx. */
export class ApiFailure extends Error {
  readonly status: number;
  constructor(status: number) {
    super(`the server answered ${status}`);
    this.name = "ApiFailure";
    this.status = status;
  }
}

export type Fetch = (input: string, init?: RequestInit) => Promise<Response>;

export class AnkrApi {
  private readonly fetcher: Fetch;
  constructor(fetcher: Fetch) {
    this.fetcher = fetcher;
  }

  private async call(path: string, init?: RequestInit): Promise<Response> {
    const answer = await this.fetcher(path, init);
    if (answer.status === 401) throw new SignedOutError();
    if (!answer.ok) throw new ApiFailure(answer.status);
    return answer;
  }

  private async json<T>(path: string, init?: RequestInit): Promise<T> {
    return (await (await this.call(path, init)).json()) as T;
  }

  private sendJson(method: string, body: unknown): RequestInit {
    return {
      method,
      headers: { "content-type": "application/json" },
      body: JSON.stringify(body),
    };
  }

  // --- Data ------------------------------------------------------------------------------------

  day(day: DayKey): Promise<DayView> {
    return this.json(`/api/days/${day}`);
  }

  async days(from: DayKey, to: DayKey): Promise<DayView[]> {
    const answer = await this.json<{ days: DayView[] }>(
      `/api/days?from=${from}&to=${to}`,
    );
    return answer.days;
  }

  /** Creates an entry; the same id again is the same entry (ADR 0010). */
  async putEntry(
    id: string,
    entry: { startedAt: number; tz: string; note: string | null },
  ): Promise<void> {
    await this.call(`/api/entries/${id}`, this.sendJson("PUT", entry));
  }

  /** Uploads one prepared JPEG to an entry; the same photo id again is the same photo. */
  async putPhoto(
    entryId: string,
    photoId: string,
    takenAt: number,
    jpeg: Uint8Array,
  ): Promise<void> {
    await this.call(`/api/entries/${entryId}/photos/${photoId}?takenAt=${takenAt}`, {
      method: "PUT",
      headers: { "content-type": "image/jpeg" },
      body: new Blob([jpeg.slice()], { type: "image/jpeg" }),
    });
  }

  /** Going to bed. */
  async closeDay(day: DayKey): Promise<void> {
    await this.call(`/api/days/${day}/close`, { method: "POST" });
  }

  settings(): Promise<SettingsView> {
    return this.json("/api/settings");
  }

  async putSettings(settings: { tz: string; dayCutoffMinutes: number }): Promise<void> {
    await this.call("/api/settings", this.sendJson("PUT", settings));
  }

  /** Saves the nudge settings; the Android app reads them with its next nudge list. */
  async putAlerts(alerts: AlertSettings): Promise<void> {
    await this.call("/api/alerts", this.sendJson("PUT", alerts));
  }

  // --- Account (ADR 0020, 0027) -------------------------------------------------------------

  account(): Promise<AccountView> {
    return this.json("/api/account");
  }

  /** Delete account: every entry, photo, setting, passkey and session on the server. */
  async deleteAccount(): Promise<void> {
    await this.call("/api/account", this.sendJson("DELETE", { confirm: true }));
  }

  // --- Sign-in (never 401) ------------------------------------------------------------------

  session(): Promise<SessionView> {
    return this.json("/api/auth/session");
  }

  /** Sign out: ends this phone's session on the server. Entries and passkeys stay. */
  async signOut(): Promise<void> {
    await this.call("/api/auth/sign-out", { method: "POST" });
  }

  /** WebAuthn options from one of the passkey routes. */
  passkeyOptions<T>(flow: "login" | "register"): Promise<T> {
    return this.json(`/api/auth/passkey/${flow}/options`, this.sendJson("POST", {}));
  }

  /** Sends the browser's WebAuthn answer; true when the Worker accepted it. */
  async passkeyVerify(flow: "login" | "register", response: unknown): Promise<boolean> {
    const answer = await this.fetcher(
      `/api/auth/passkey/${flow}/verify`,
      this.sendJson("POST", response),
    );
    return answer.ok;
  }
}

/** The export download: a link the phone saves, not a fetch (ADR 0020). */
export const EXPORT_URL = "/api/account/export";

/** Where the Google sign-in starts: a page navigation, not a fetch. */
export const GOOGLE_START = "/api/auth/google/start";
