// Which pages the shell keeps on screen and in what role (ADR 0023). Today and Days stay mounted
// once shown, hidden when not in view, so swiping or tapping back to them shows them as they were
// (data, scroll, finished animations) instead of building them again. Add (camera) and Settings
// mount only while they are in view.
//
// The slots come back in one fixed order whatever their roles, so React never moves a page's DOM
// node: a moved node loses its scroll and replays its animations. Layering is done by z-index in
// ./app.css. Pure, so it is unit-tested (test/app-stage.test.ts).

/** Pages kept mounted once shown: the two a swipe moves between. */
export const KEPT_PAGES: readonly string[] = ["/", "/days"];

const ORDER: readonly string[] = ["/", "/days", "/add", "/settings"];

/** current: in view; leaving: playing its exit; peek: coming in under a swipe; parked: hidden. */
export type SlotRole = "current" | "leaving" | "peek" | "parked";

export interface Slot {
  path: string;
  role: SlotRole;
}

export function stageSlots(stage: {
  current: string;
  leaving: string | null;
  peek: string | null;
  /** Kept pages shown (or prepared) so far. */
  kept: ReadonlySet<string>;
}): Slot[] {
  const roles = new Map<string, SlotRole>();
  for (const path of stage.kept) {
    if (KEPT_PAGES.includes(path)) roles.set(path, "parked");
  }
  if (stage.leaving !== null) roles.set(stage.leaving, "leaving");
  if (stage.peek !== null) roles.set(stage.peek, "peek");
  roles.set(stage.current, "current");
  return [...roles]
    .map(([path, role]) => ({ path, role }))
    .sort((a, b) => rank(a.path) - rank(b.path) || a.path.localeCompare(b.path));
}

function rank(path: string): number {
  const i = ORDER.indexOf(path);
  return i < 0 ? ORDER.length : i;
}
