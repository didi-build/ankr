import "../../components/rhythm-base/rhythm.css";
import "../app-frame.css";
import "./TodayScreen.css";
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
  /** When set, the entry pager is open on these pages. */
  pager?: { entries: PagerEntry[]; startIndex: number };
  onOpenEntry?: (id: string) => void;
  onClosePager?: () => void;
  onLogFood?: () => void;
  onGoingToBed?: () => void;
  onSettings?: () => void;
  onNav?: (tab: Tab) => void;
};

/** Home: the day as a timeline, led by the one next step. */
export function TodayScreen(props: TodayScreenProps) {
  const { dateLabel, headline, countdown, sub, showBed = false, rows, pager } = props;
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
          hiddenEntryId={pager ? pager.entries[pager.startIndex]?.id : undefined}
        />
      </main>
      <div className="r-nav-space" aria-hidden="true" />
      {pager ? (
        <EntryPager
          entries={pager.entries}
          startIndex={pager.startIndex}
          onClose={props.onClosePager}
        />
      ) : (
        <div className="r-app-nav">
          <NavBar active="today" onGo={props.onNav} />
        </div>
      )}
    </div>
  );
}
