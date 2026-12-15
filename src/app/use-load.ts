// Loading data for a page: the answer, a reload, and the sign-in redirect on `SignedOutError`.

import { useCallback, useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import { SignedOutError } from "./api.ts";

export type Loaded<T> =
  { state: "loading" } | { state: "ready"; data: T } | { state: "failed" };

export function useLoad<T>(
  load: () => Promise<T>,
  deps: unknown[],
): [Loaded<T>, () => void] {
  const navigate = useNavigate();
  const [result, setResult] = useState<Loaded<T>>({ state: "loading" });
  const [round, setRound] = useState(0);
  const reload = useCallback(() => setRound((r) => r + 1), []);
  useEffect(() => {
    let live = true;
    load().then(
      (data) => live && setResult({ state: "ready", data }),
      (error: unknown) => {
        if (!live) return;
        if (error instanceof SignedOutError) navigate("/signin/", { replace: true });
        else setResult({ state: "failed" });
      },
    );
    return () => {
      live = false;
    };
  }, [...deps, round]);
  // Coming back to the app reloads, so a day logged on another device shows up.
  useEffect(() => {
    const onVisible = () => {
      if (document.visibilityState === "visible") reload();
    };
    document.addEventListener("visibilitychange", onVisible);
    return () => document.removeEventListener("visibilitychange", onVisible);
  }, [reload]);
  return [result, reload];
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
