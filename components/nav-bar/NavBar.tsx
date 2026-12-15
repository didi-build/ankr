import "../rhythm-base/rhythm.css";
import "./NavBar.css";
import { DaysIcon, PlusIcon, TodayIcon } from "../rhythm-base/icons.js";

export type Tab = "today" | "add" | "days";

export type NavBarProps = {
  active: Tab;
  onGo?: (tab: Tab) => void;
};

const TABS: { tab: Tab; label: string; Icon: typeof TodayIcon }[] = [
  { tab: "today", label: "Today", Icon: TodayIcon },
  { tab: "days", label: "Days", Icon: DaysIcon },
  // Add sits at the end (Didi, 2026-12-15), so Today and Days are neighbours for a swipe.
  { tab: "add", label: "Add a log", Icon: PlusIcon },
];

/** The app's bottom nav: Today / Days / Add as icons in one capsule. */
export function NavBar({ active, onGo }: NavBarProps) {
  const index = Math.max(
    0,
    TABS.findIndex((t) => t.tab === active),
  );
  return (
    <div className="r-nav">
      <nav aria-label="Main" className="r-nav-capsule">
        <span
          className="r-nav-thumb"
          aria-hidden="true"
          style={{ transform: `translateX(${index * 75}px)` }}
        />
        <div className="r-nav-tabs">
          {TABS.map(({ tab, label, Icon }) => (
            <button
              key={tab}
              type="button"
              className="r-bare r-press r-nav-tab"
              aria-label={label}
              aria-current={tab === active ? "page" : undefined}
              onClick={() => onGo?.(tab)}
            >
              <Icon />
            </button>
          ))}
        </div>
      </nav>
    </div>
  );
}
