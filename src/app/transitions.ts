// Which enter animation a page plays, from where the phone came from (Rhythm prototype README,
// "Transitions"). Tabs slide toward their side of the nav; Settings pushes in and pops back.
// Pure, so it is unit-tested; the classes are in ./app.css.

const TAB_ORDER: Record<string, number> = { "/": 0, "/add": 1, "/days": 2 };

export function transitionFor(from: string, to: string): string {
  if (to === "/settings") return "app-push";
  if (from === "/settings") return "app-pop";
  const a = TAB_ORDER[from];
  const b = TAB_ORDER[to];
  if (a === undefined || b === undefined) return "app-open";
  return b > a ? "app-tab-r" : "app-tab-l";
}
