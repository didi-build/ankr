import "../../components/rhythm-base/rhythm.css";
import "../app-frame.css";
import "./DaysScreen.css";
import { DayStrip, type DayStripProps } from "../../components/day-strip/DayStrip.js";
import {
  EntrySheet,
  type EntrySheetProps,
} from "../../components/entry-sheet/EntrySheet.js";
import { NavBar, type Tab } from "../../components/nav-bar/NavBar.js";
import { Segmented } from "../../components/segmented/Segmented.js";
import {
  TrendSummary,
  type TrendSummaryProps,
} from "../../components/trend-summary/TrendSummary.js";
import { WeekDots, type WeekDay } from "../../components/week-dots/WeekDots.js";

export type DaysView = "Photos" | "Trends";

export type DaysScreenProps = {
  view: DaysView;
  /** Photos: one strip per day, newest first. */
  days: Omit<DayStripProps, "onOpenLog">[];
  /** Trends: the last seven days and their summaries. */
  week: WeekDay[];
  summary: TrendSummaryProps;
  /**
   * The days are still on their way: the header shows as usual and the list shows placeholder
   * day cards that the data replaces in place (ADR 0023).
   */
  loading?: boolean;
  /** When set, the bottom sheet is open on this entry. */
  sheet?: Omit<EntrySheetProps, "onClose">;
  onView?: (view: DaysView) => void;
  onOpenLog?: (id: string) => void;
  /** The sheet started closing (the app brings its nav back). */
  onSheetClosing?: () => void;
  onCloseSheet?: () => void;
  onNav?: (tab: Tab) => void;
  /**
   * Draws the screen's own bottom nav (default). The app passes false and draws one shared nav,
   * so its thumb slides between tabs and it stays put while pages change.
   */
  nav?: boolean;
};

/** Looking back: each day's logs as photos, or the week's rhythm as trends. */
export function DaysScreen(props: DaysScreenProps) {
  const { view, days, week, summary, sheet } = props;
  return (
    <div className="r-screen">
      <header className="r-days-head">
        <h1 className="r-headline">Looking back</h1>
        <Segmented
          options={["Photos", "Trends"]}
          value={view}
          onChange={(v) => props.onView?.(v as DaysView)}
        />
      </header>
      <main className="r-days-main" aria-busy={props.loading || undefined}>
        {props.loading ? (
          <DaysPlaceholder />
        ) : view === "Photos" ? (
          days.map((d) => <DayStrip key={d.label} {...d} onOpenLog={props.onOpenLog} />)
        ) : (
          <>
            <WeekDots days={week} />
            <TrendSummary {...summary} />
          </>
        )}
      </main>
      <div className="r-nav-space" aria-hidden="true" />
      {sheet ? (
        <EntrySheet
          {...sheet}
          onClosing={props.onSheetClosing}
          onClose={props.onCloseSheet}
        />
      ) : (
        props.nav !== false && (
          <div className="r-app-nav">
            <NavBar active="days" onGo={props.onNav} />
          </div>
        )
      )}
    </div>
  );
}

/** Three day cards as shapes: a label, the track line and a few logs on it. */
function DaysPlaceholder() {
  const card = (key: number) => (
    <section key={key} className="r-day r-days-ph">
      <div className="r-day-head">
        <span className="r-skel r-days-ph-label" />
        <span className="r-skel r-days-ph-meta" />
      </div>
      <div className="r-day-track">
        <span className="r-day-line" />
        {[8, 36, 66].map((left) => (
          <span
            key={left}
            className="r-skel r-days-ph-log"
            style={{ left: `${left}%` }}
          />
        ))}
      </div>
      <span className="r-skel r-days-ph-meta" />
    </section>
  );
  return (
    <div className="r-days-ph-list" aria-hidden="true">
      {[0, 1, 2].map(card)}
    </div>
  );
}
