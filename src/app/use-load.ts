// Loading data for a page through the shared cache (./data-cache.ts, ADR 0023): what is already
// known shows on the first frame, and a refresh runs quietly behind it. Also the reload after a
// write and the sign-in redirect on `SignedOutError`.

import { useCallback, useEffect, useRef, useSyncExternalStore } from "react";
import { useNavigate } from "react-router-dom";
import { SignedOutError } from "./api.ts";
import { useApp } from "./context.tsx";
import type { Query } from "./data-cache.ts";
import { forgetCutoff } from "./remembered-cutoff.ts";

export type Loaded<T> =
  { state: "loading" } | { state: "ready"; data: T } | { state: "failed" };

/**
 * The page's data for `query`. Ready as soon as anything is known (even while it refreshes, or if
 * the refresh failed); loading only the first time; failed only when nothing was ever loaded.
 * The returned `reload` marks every cached answer out of date, for after a write.
 */
export function useLoad<T>(query: Query<T>): [Loaded<T>, () => void] {
  const { cache } = useApp();
  const navigate = useNavigate();
  const entry = useSyncExternalStore(cache.subscribe, () => cache.peek<T>(query.key));
  const reload = useCallback(() => cache.invalidateAll(), [cache]);

  // Ask the server when the key is new, stale or old. `entry.stale` and `entry.fetching` are in the
  // deps so a write elsewhere (Add, Going to bed) refreshes a page that stays mounted.
  const { key } = query;
  const loadRef = useLatest(query.load);
  useEffect(() => {
    if (!cache.needsLoad(key)) return;
    cache.load({ key, load: () => loadRef.current() }).catch((error: unknown) => {
      if (error instanceof SignedOutError) {
        forgetCutoff();
        navigate("/signin/", { replace: true });
      }
    });
  }, [cache, key, entry.stale, entry.fetching, navigate, loadRef]);

  // Coming back to the app refreshes, so a day logged on another device shows up.
  useEffect(() => {
    const onVisible = () => {
      if (document.visibilityState === "visible") cache.invalidateAll();
    };
    document.addEventListener("visibilitychange", onVisible);
    return () => document.removeEventListener("visibilitychange", onVisible);
  }, [cache]);

  if (entry.data !== undefined) return [{ state: "ready", data: entry.data }, reload];
  if (entry.error !== undefined && !entry.fetching)
    return [{ state: "failed" }, reload];
  return [{ state: "loading" }, reload];
}

/** A ref that always holds the latest value, so effects can call it without re-running. */
function useLatest<T>(value: T): { readonly current: T } {
  const ref = useRef(value);
  ref.current = value;
  return ref;
}

/**
 * For an action's failure: sends the person to sign in when the session is gone, and otherwise
 * calls `onOther` (or does nothing; the page stays as it was).
 */
export function useSignedOutGuard(
  onOther?: (error: unknown) => void,
): (error: unknown) => void {
  const navigate = useNavigate();
  return (error) => {
    if (error instanceof SignedOutError) navigate("/signin/", { replace: true });
    else onOther?.(error);
  };
}
