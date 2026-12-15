import "../rhythm-base/rhythm.css";
import "./DayStrip.css";
import type { Photo } from "../photo-stack/photo.js";
import { PhotoStack } from "../photo-stack/PhotoStack.js";
import { trackLeft } from "./track.js";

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

export function DayStrip({ label, meta, gaps, logs, onOpenLog }: DayStripProps) {
  return (
    <section className="r-day r-rise">
      <div className="r-day-head">
        <span className="r-day-label">{label}</span>
        <span className="r-day-meta r-tn">{meta}</span>
      </div>
      <div className="r-day-track">
        <span className="r-day-line" />
        {logs.map((log) => (
          <button
            key={log.id}
            type="button"
            className="r-day-log r-press"
            aria-label={`${log.name} at ${log.time}`}
            style={{ left: trackLeft(log.hour, 38) }}
            onClick={() => onOpenLog?.(log.id)}
          >
            <PhotoStack photos={log.photos.slice(0, 2)} size={34} small />
            <span className="r-day-dot" />
            <span className="r-day-time r-tn">{log.time}</span>
          </button>
        ))}
      </div>
      <span className="r-day-gaps r-tn">{gaps}</span>
    </section>
  );
}
