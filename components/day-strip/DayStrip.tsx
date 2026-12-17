import "../rhythm-base/rhythm.css";
import "./DayStrip.css";
import { useLayoutEffect, useRef, useState } from "react";
import type { Photo } from "../photo-stack/photo.js";
import { PhotoStack } from "../photo-stack/PhotoStack.js";
import { placeLogs } from "./lanes.js";

export type DayLog = {
  id: string;
  /** Hours since the day's midnight, for the position (25.5 = 1:30 am the next day). */
  hour: number;
  /** "12:10" */
  time: string;
  name: string;
  photos: Photo[];
};

export type DayStripProps = {
  /** "Today", "Sunday" */
  label: string;
  /** "10:30 am to 12:50 am" */
  meta: string;
  /** "Gaps: 3h 45m · 6h 25m" */
  gaps: string;
  logs: DayLog[];
  onOpenLog?: (id: string) => void;
};

/** The track's width before it is measured: a phone-width card (390 - 2×16 page - 2×16 card). */
const DEFAULT_TRACK_WIDTH = 326;
/** Line position and stem ends, in px from the track's top. Kept in step with DayStrip.css. */
const LINE_Y = 72;
const STEM_ABOVE_TOP = 56;
const STEM_BELOW_BOTTOM = 89;

/** The strip's track width in px, followed as the card resizes. */
function useTrackWidth() {
  const ref = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(DEFAULT_TRACK_WIDTH);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const measure = () => {
      const w = Math.round(el.clientWidth);
      if (w > 0) setWidth(w);
    };
    measure();
    if (typeof ResizeObserver === "undefined") return;
    const ro = new ResizeObserver(measure);
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, width] as const;
}

/**
 * One day on Looking back > Photos: each log's dot sits at its true time on a 6 am to 2 am line;
 * photos and times alternate above and below the line, each joined to its dot by a short stem.
 */
export function DayStrip({ label, meta, gaps, logs, onOpenLog }: DayStripProps) {
  const [trackRef, width] = useTrackWidth();
  const places = placeLogs(
    logs.map((l) => l.hour),
    width,
  );
  const hasBelow = places.some((p) => p.lane === "below");
  return (
    <section className="r-day r-rise">
      <div className="r-day-head">
        <span className="r-day-label">{label}</span>
        <span className="r-day-meta r-tn">{meta}</span>
      </div>
      <div
        ref={trackRef}
        className={`r-day-track${hasBelow ? "" : " r-day-track--above"}`}
      >
        <span className="r-day-line" />
        <svg className="r-day-stems" width={width} height="100%" aria-hidden="true">
          {places.map((p, i) =>
            p.lane === "above" ? (
              <line
                key={i}
                x1={p.itemX}
                y1={STEM_ABOVE_TOP}
                x2={p.dotX}
                y2={LINE_Y - 5}
              />
            ) : (
              <line
                key={i}
                x1={p.dotX}
                y1={LINE_Y + 5}
                x2={p.itemX}
                y2={STEM_BELOW_BOTTOM}
              />
            ),
          )}
        </svg>
        {places.map((p, i) => (
          <span key={i} className="r-day-dot" style={{ left: p.dotX }} />
        ))}
        {logs.map((log, i) => {
          const p = places[i]!;
          return (
            <button
              key={log.id}
              type="button"
              className={`r-day-log r-day-log--${p.lane} r-press`}
              aria-label={`${log.name} at ${log.time}`}
              style={{ left: p.itemX }}
              onClick={() => onOpenLog?.(log.id)}
            >
              <PhotoStack photos={log.photos.slice(0, 2)} size={34} small />
              <span className="r-day-time r-tn">{log.time}</span>
            </button>
          );
        })}
      </div>
      <span className="r-day-gaps r-tn">{gaps}</span>
    </section>
  );
}
