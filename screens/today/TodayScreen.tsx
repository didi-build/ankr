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
   * The day's data is still on its way: the header keeps the date, and the headline and timeline
   * show placeholder shapes that the data replaces in place (ADR 0023).
   */
  loading?: boolean;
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
  const loading = props.loading === true;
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
        {loading ? (
          <TodayHeadPlaceholder />
        ) : (
          <h1 className="r-headline r-rise">{headline}</h1>
        )}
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
      <main className="r-today-main" aria-busy={loading || undefined}>
        {loading ? (
          <TimelinePlaceholder />
        ) : (
          <Timeline
            rows={rows}
            onOpenEntry={props.onOpenEntry}
            onLogFood={props.onLogFood}
            hiddenEntryId={shownId}
          />
        )}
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

/** The headline and its line, as shapes. */
function TodayHeadPlaceholder() {
  return (
    <div className="r-today-ph-head" aria-hidden="true">
      <span className="r-skel r-today-ph-headline" />
      <span className="r-skel r-today-ph-sub" />
    </div>
  );
}

/** Two entries and the gap between them, as shapes on the timeline's rail. */
function TimelinePlaceholder() {
  const entry = (
    <div className="r-today-ph-row">
      <span className="r-skel r-today-ph-time" />
      <span className="r-today-ph-dot" />
      <span className="r-today-ph-card">
        <span className="r-skel r-today-ph-photo" />
        <span className="r-today-ph-lines">
          <span className="r-skel r-today-ph-name" />
          <span className="r-skel r-today-ph-note" />
        </span>
      </span>
    </div>
  );
  const gap = (
    <div className="r-today-ph-row r-today-ph-gap">
      <span />
      <span className="r-today-ph-rail" />
      <span />
    </div>
  );
  return (
    <div className="r-today-ph" aria-hidden="true">
      {entry}
      {gap}
      {entry}
    </div>
  );
}
