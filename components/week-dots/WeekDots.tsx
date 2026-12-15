import "../rhythm-base/rhythm.css";
import "./WeekDots.css";
import { trackLeft } from "../day-strip/track.js";

export type WeekDay = {
  /** "Mon" */
  day: string;
  /** Each log's time as hours since the day's midnight (25.5 = 1:30 am the next day). */
  hours: number[];
};

export type WeekDotsProps = {
  days: WeekDay[];
};

/** The week at a glance: when each day's logs happened, so the rhythm shows as columns. */
export function WeekDots({ days }: WeekDotsProps) {
  return (
    <section className="r-week r-swap" aria-label="Logs this week">
      <div className="r-week-row r-week-axis r-tn" aria-hidden="true">
        <span />
        <div className="r-week-axis-track">
          <span style={{ left: 0 }}>6 am</span>
          <span style={{ left: "28%" }}>12 pm</span>
          <span style={{ left: "58%" }}>6 pm</span>
          <span style={{ right: 0 }}>2 am</span>
        </div>
      </div>
      {days.map((d) => (
        <div key={d.day} className="r-week-row" style={{ height: 26 }}>
          <span className="r-week-day">{d.day}</span>
          <div className="r-week-track">
            <span className="r-week-line" />
            {d.hours.map((h, i) => (
              <span key={i} className="r-week-dot" style={{ left: trackLeft(h, 12) }} />
            ))}
          </div>
        </div>
      ))}
    </section>
  );
}
