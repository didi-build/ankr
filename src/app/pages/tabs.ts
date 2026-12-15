import type { Tab } from "../../../components/nav-bar/NavBar.js";

/** Where each nav tab lives. `/add` is also the Log food shortcut's address. */
export function tabPath(tab: Tab): string {
  return tab === "today" ? "/" : `/${tab}`;
}
