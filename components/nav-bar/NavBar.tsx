import "../rhythm-base/rhythm.css";
import "./NavBar.css";
import { useRef } from "react";
import { DaysIcon, PlusIcon, TodayIcon } from "../rhythm-base/icons.js";
import { usePillGlide } from "../rhythm-base/pill-glide.js";

/** Each tab's width: the pill moves this far per tab. */
const TAB_STEP_PX = 75;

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
  const thumb = useRef<HTMLSpanElement>(null);
  usePillGlide(thumb, index, (i) => i * TAB_STEP_PX);
  return (
    <div className="r-nav">
      <nav aria-label="Main" className="r-nav-capsule">
        <span ref={thumb} className="r-nav-thumb" aria-hidden="true" />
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
