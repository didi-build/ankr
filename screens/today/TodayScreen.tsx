import "../../components/rhythm-base/rhythm.css";
import "../app-frame.css";
import "./TodayScreen.css";
import { useState } from "react";
import { Button } from "../../components/button/Button.js";
import {
  EntryPager,
  type PagerEntry,
} from "../../components/entry-pager/EntryPager.js";
import { NavBar, type Tab } from "../../components/nav-bar/NavBar.js";
import { SlidersIcon } from "../../components/rhythm-base/icons.js";
import { Timeline, type TimelineRow } from "../../components/timeline/Timeline.js";

export type TodayScreenProps = {
  /** "Monday, Dec 14" */
  dateLabel: string;
  /** The one next step: "Next: snack", "Snack time", "Day closed". */
  headline: string;
  /** Time until the next window, when one is coming: "48 min", with its start "3:10". */
  countdown?: { value: string; around: string };
  /** A quiet line under the headline instead of a countdown. */
  sub?: string;
  /** Offers "Going to bed" (after 9 pm). */
  showBed?: boolean;
  rows: TimelineRow[];
  /**
   * When set, the entry pager is open on these pages. `animate` grows it from the tapped card and
   * shrinks it back into the current entry's card (the app; the gallery's stills leave it off).
   */
  pager?: { entries: PagerEntry[]; startIndex: number; animate?: boolean };
  onOpenEntry?: (id: string) => void;
  /** The pager started closing (the app brings its nav back). */
  onPagerClosing?: () => void;
  /** The pager finished closing. */
  onClosePager?: () => void;
  onLogFood?: () => void;
  onGoingToBed?: () => void;
  onSettings?: () => void;
  onNav?: (tab: Tab) => void;
  /**
   * Draws the screen's own bottom nav (default). The app passes false and draws one shared nav,
   * so its thumb slides between tabs and it stays put while pages change.
   */
  nav?: boolean;
};

/** Home: the day as a timeline, led by the one next step. */
export function TodayScreen(props: TodayScreenProps) {
  const { dateLabel, headline, countdown, sub, showBed = false, rows, pager } = props;
  // The entry the pager is on, so its card stays hidden while the pager covers it.
  const [pagerAt, setPagerAt] = useState<number | null>(null);
  const [pagerClosing, setPagerClosing] = useState(false);
  const shownId =
    pager && !pagerClosing ? pager.entries[pagerAt ?? pager.startIndex]?.id : undefined;
  return (
    <div className="r-screen">
      <header className="r-today-head">
        <button
          type="button"
          className="r-bare r-press r-today-settings"
          aria-label="My rhythm settings"
          onClick={props.onSettings}
        >
          <SlidersIcon size={22} />
        </button>
        <p className="r-kick">{dateLabel}</p>
        <h1 className="r-headline r-rise">{headline}</h1>
        {countdown !== undefined && (
          <p className="r-today-count r-tn">
            in <b className="r-pop">{countdown.value}</b> · next nudge at{" "}
            {countdown.around}
          </p>
        )}
        {sub !== undefined && <p className="r-sub">{sub}</p>}
        {showBed && (
          <div className="r-today-actions">
            <Button onClick={props.onGoingToBed}>Going to bed</Button>
            <Button variant="outline" onClick={props.onLogFood}>
              Log a snack
            </Button>
          </div>
        )}
      </header>
      <main className="r-today-main">
        <Timeline
          rows={rows}
          onOpenEntry={props.onOpenEntry}
          onLogFood={props.onLogFood}
          hiddenEntryId={shownId}
        />
      </main>
      <div className="r-nav-space" aria-hidden="true" />
      {pager ? (
        <EntryPager
          entries={pager.entries}
          startIndex={pager.startIndex}
          animate={pager.animate}
          onChange={setPagerAt}
          onClosing={() => {
            setPagerClosing(true);
            props.onPagerClosing?.();
          }}
          onClose={() => {
            setPagerAt(null);
            setPagerClosing(false);
            props.onClosePager?.();
          }}
        />
      ) : (
        props.nav !== false && (
          <div className="r-app-nav">
            <NavBar active="today" onGo={props.onNav} />
          </div>
        )
      )}
    </div>
  );
}
