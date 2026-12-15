import "../rhythm-base/rhythm.css";
import "./TrendSummary.css";
import { SunriseIcon } from "../rhythm-base/icons.js";

export type TrendSummaryProps = {
  /** Average time between logs this week: "3h 50m". */
  averageGap: string;
  /** "Your rhythm is 3 to 4 h." */
  rhythmNote: string;
  /** Average first log: "9:50" with "am". */
  firstLog: { time: string; period: string };
  /** Average last log: "8:40" with "pm". */
  lastLog: { time: string; period: string };
  /** "~4" */
  logsPerDay: string;
  /** Logs on each of the last seven days, oldest first; the last is today (so far). */
  dailyCounts: number[];
};

/** The bento under the week dots on Days → Trends. Gentle numbers only: no scores, no targets. */
export function TrendSummary({
  averageGap,
  rhythmNote,
  firstLog,
  lastLog,
  logsPerDay,
  dailyCounts,
}: TrendSummaryProps) {
  return (
    <div className="r-trend">
      <section className="r-trend-tile r-trend-gap r-swap">
        <span className="r-trend-label">Time between logs</span>
        <div className="r-trend-gap-row">
          <span className="r-trend-gap-value r-tn">{averageGap}</span>
          <div className="r-trend-gap-art" aria-hidden="true">
            <span className="n" />
            <span className="l" />
            <span className="n" />
            <span className="l" />
            <span className="n" />
            <span className="l" />
            <span className="n" />
          </div>
        </div>
        <span className="r-trend-gap-foot">On average this week. {rhythmNote}</span>
      </section>
      <section className="r-trend-tile r-trend-first r-swap">
        <span className="r-trend-label">First log</span>
        <SunriseIcon size={28} stroke="#0D0D0D" />
        <span className="r-trend-first-value r-tn">{firstLog.time}</span>
        <span className="r-trend-foot">{firstLog.period}, on average.</span>
      </section>
      <section className="r-trend-tile r-swap">
        <span className="r-trend-label">Last log</span>
        <span className="r-trend-last-value r-tn">
          {lastLog.time} <small>{lastLog.period}</small>
        </span>
      </section>
      <section className="r-trend-tile r-trend-count r-swap">
        <span className="r-trend-label">Logs a day</span>
        <div className="r-trend-count-row">
          <span className="r-trend-last-value r-tn">{logsPerDay}</span>
          <div className="r-trend-bars" aria-hidden="true">
            {dailyCounts.map((n, i) => (
              <span
                key={i}
                className={i === dailyCounts.length - 1 ? "is-today" : undefined}
                style={{ height: Math.max(4, n * 4) }}
              />
            ))}
          </div>
        </div>
      </section>
    </div>
  );
}
