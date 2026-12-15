import "../rhythm-base/rhythm.css";
import "./Timeline.css";
import type { Photo } from "../photo-stack/photo.js";
import { PhotoStack } from "../photo-stack/PhotoStack.js";

/** One row of the day timeline, top to bottom. */
export type TimelineRow =
  | {
      kind: "entry";
      id: string;
      /** Clock time of the entry's first photo, for example "12:10". */
      time: string;
      /** Name from the time of day: Breakfast, Lunch, Afternoon snack… */
      name: string;
      note: string;
      photos: Photo[];
    }
  | {
      /** The time between two entries, drawn to scale. */
      kind: "gap";
      minutes: number;
      label: string;
    }
  | {
      /** From the last entry to now, in accent, growing toward the next window. */
      kind: "live";
      minutes: number;
      label: string;
    }
  | {
      /** The next eating window. `open` once the window has started. */
      kind: "next";
      time: string;
      name: string;
      note: string;
      open: boolean;
    }
  | {
      /** A window after the next one, faded. */
      kind: "later";
      time: string;
      name: string;
    }
  | {
      /** A marker on the rail, for example Bed. */
      kind: "mark";
      time: string;
      label: string;
    };

export type TimelineProps = {
  rows: TimelineRow[];
  /** Tapping an entry card. */
  onOpenEntry?: (id: string) => void;
  /** The "Log food" button on an open window. */
  onLogFood?: () => void;
  /** An entry hidden while its pager is open over it. */
  hiddenEntryId?: string;
};

/** Gap rows scale with real minutes, so the spacing between meals shows at a glance. */
export function gapHeight(minutes: number): number {
  return Math.max(24, Math.round(minutes * 0.22));
}

export function Timeline({
  rows,
  onOpenEntry,
  onLogFood,
  hiddenEntryId,
}: TimelineProps) {
  return (
    <div className="r-tl">
      {rows.map((row, i) => {
        switch (row.kind) {
          case "entry":
            return (
              <div key={row.id} className="r-tl-row r-tl-entry">
                <span className="r-tl-time r-tn">{row.time}</span>
                <span className="r-tl-dot" />
                <button
                  type="button"
                  className="r-tl-card r-press"
                  data-entry-id={row.id}
                  aria-label={`Open ${row.name}, ${row.time}`}
                  style={{ opacity: hiddenEntryId === row.id ? 0 : 1 }}
                  onClick={() => onOpenEntry?.(row.id)}
                >
                  <PhotoStack photos={row.photos} />
                  <span className="r-tl-card-text">
                    <span className="r-tl-name">{row.name}</span>
                    <span className="r-tl-note">{row.note}</span>
                  </span>
                </button>
              </div>
            );
          case "gap":
            return (
              <div
                key={`gap-${i}`}
                className="r-tl-row"
                style={{ height: gapHeight(row.minutes) }}
              >
                <span />
                <span className="r-tl-rail" />
                <span className="r-tl-gap-label r-tn">{row.label}</span>
              </div>
            );
          case "live":
            return (
              <div
                key={`live-${i}`}
                className="r-tl-row"
                style={{ height: gapHeight(row.minutes) }}
              >
                <span />
                <span className="r-tl-live-rail" />
                <span className="r-tl-live-label r-tn">{row.label}</span>
              </div>
            );
          case "next":
            return (
              <div
                key={`next-${i}`}
                className={`r-tl-row r-tl-next${row.open ? " r-tl-next--open" : ""}`}
              >
                <span className="r-tl-time r-tn">{row.time}</span>
                <span className="r-tl-node">
                  <span className="r-tl-node-ring" />
                  <span className="r-tl-node-core" />
                </span>
                <div className="r-tl-next-card">
                  <div className="r-tl-next-text">
                    <span className="r-tl-next-name">{row.name}</span>
                    <span className="r-tl-next-note r-tn">{row.note}</span>
                  </div>
                  {row.open && (
                    <button
                      type="button"
                      className="r-tl-log r-press"
                      onClick={onLogFood}
                    >
                      Log food
                    </button>
                  )}
                </div>
              </div>
            );
          case "later":
            return (
              <div key={`later-${i}`} className="r-tl-row r-tl-later">
                <span className="r-tl-time r-tn">{row.time}</span>
                <span className="r-tl-later-dot" />
                <span className="r-tl-later-name">{row.name}</span>
              </div>
            );
          case "mark":
            return (
              <div key={`mark-${i}`} className="r-tl-row r-tl-mark">
                <span className="r-tl-time r-tn">{row.time}</span>
                <span className="r-tl-mark-dot" />
                <span className="r-tl-mark-label">{row.label}</span>
              </div>
            );
        }
      })}
    </div>
  );
}
