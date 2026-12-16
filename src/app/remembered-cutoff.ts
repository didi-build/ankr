// The day cutoff from the last settings answer, kept on the phone (ADR 0023) so a later open can
// draw Today straight away instead of waiting for `GET /api/settings`. A number of minutes, not
// personal data. Forgotten on sign-out, on account delete and when the session turns out to be gone,
// so a signed-out phone still waits for the settings answer (which decides landing or sign-in).

const KEY = "ankr.dayCutoffMinutes";

type Store = Pick<Storage, "getItem" | "setItem" | "removeItem">;

function store(): Store | null {
  try {
    return localStorage;
  } catch {
    return null;
  }
}

export function rememberedCutoff(from: Store | null = store()): number | null {
  const raw = from?.getItem(KEY);
  if (raw == null || !/^\d+$/.test(raw)) return null;
  const minutes = Number(raw);
  return minutes < 24 * 60 ? minutes : null;
}

export function rememberCutoff(minutes: number, to: Store | null = store()): void {
  try {
    to?.setItem(KEY, String(minutes));
  } catch {
    // Storage full or blocked: the next open waits for the settings answer, as before.
  }
}

export function forgetCutoff(from: Store | null = store()): void {
  try {
    from?.removeItem(KEY);
  } catch {
    // Nothing to forget.
  }
}
