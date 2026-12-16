// What every page shares: the API client, the phone's time zone, the day cutoff and the data cache
// (ADR 0023), and a clock that ticks each minute so countdowns move.

import { createContext, useContext, useEffect, useState } from "react";
import type { Clock } from "../core/ports.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../core/types.ts";
import { AnkrApi } from "./api.ts";
import { DataCache } from "./data-cache.ts";

export interface AppEnv {
  api: AnkrApi;
  /** The phone's IANA time zone. */
  tz: string;
  /** Minutes after midnight before which a log counts for the day before. */
  cutoffMinutes: number;
  /** What the server last answered, shared by every page (ADR 0023). */
  cache: DataCache;
}

export const AppContext = createContext<AppEnv>({
  api: new AnkrApi((input, init) => fetch(input, init)),
  tz: Intl.DateTimeFormat().resolvedOptions().timeZone,
  cutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES,
  cache: new DataCache(),
});

export function useApp(): AppEnv {
  return useContext(AppContext);
}

/** What a page tells the shell: that it is covered by an overlay, so the shared nav hides. */
export const OverlayContext = createContext<(open: boolean) => void>(() => {});

/** Hides the shared nav while `open` is true (the entry pager on Today, the sheet on Days). */
export function useOverlay(open: boolean): void {
  const setOverlay = useContext(OverlayContext);
  useEffect(() => {
    setOverlay(open);
    return () => setOverlay(false);
  }, [open, setOverlay]);
}

/** A clock that re-renders the page at the start of each minute. */
export function useMinuteClock(): Clock {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>;
    const tick = () => {
      setNow(Date.now());
      timer = setTimeout(tick, 60_000 - (Date.now() % 60_000) + 50);
    };
    timer = setTimeout(tick, 60_000 - (Date.now() % 60_000) + 50);
    const onVisible = () => {
      if (document.visibilityState === "visible") setNow(Date.now());
    };
    document.addEventListener("visibilitychange", onVisible);
    return () => {
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", onVisible);
    };
  }, []);
  return { now: () => now };
}
