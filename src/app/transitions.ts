// Which transition a page change plays, from where the phone came from and where it goes (Rhythm
// prototype, Main.dc.html and rhythm.css "App shell"). Tabs slide toward their side of the nav
// (Today, Add, Days); Settings pushes in and pops back; anything else opens. The new page plays
// `in-<name>` while the old one plays `out-<name>`, both in ./app.css.
// Pure, so it is unit-tested.

export type Transition = "tab-r" | "tab-l" | "push" | "pop" | "open";

const TAB_ORDER: Record<string, number> = { "/": 0, "/add": 1, "/days": 2 };

/** How long the old page stays on screen: the longest exit (push, 360 ms) plus a frame. */
export const EXIT_MS = 380;

export function transitionFor(from: string, to: string): Transition {
  if (to === "/settings") return "push";
  if (from === "/settings") return "pop";
  const a = TAB_ORDER[from];
  const b = TAB_ORDER[to];
  if (a === undefined || b === undefined) return "open";
  return b > a ? "tab-r" : "tab-l";
}

/** The nav shows on the three tabs, and hides while a page covers itself with an overlay. */
export function showsNav(pathname: string, overlay: boolean): boolean {
  return !overlay && TAB_ORDER[pathname] !== undefined;
}
