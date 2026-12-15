import "../rhythm-base/rhythm.css";
import "../photo-stack/PhotoStack.css";
import "./EntryPager.css";
import { useEffect, useRef, useState } from "react";
import { Chip } from "../chip/Chip.js";
import { photoLook, type Photo } from "../photo-stack/photo.js";
import {
  ChevronDownIcon,
  ChevronLeftIcon,
  ChevronRightIcon,
} from "../rhythm-base/icons.js";

export type PagerEntry = {
  id: string;
  /** "12:10" */
  time: string;
  /** "Monday, Dec 14" */
  dateLabel: string;
  name: string;
  note: string;
  photos: Photo[];
  /** "2h 30m after breakfast", when there is an entry before it. */
  gapLabel?: string;
};

export type EntryPagerProps = {
  entries: PagerEntry[];
  /** The entry shown first. */
  startIndex?: number;
  onClose?: () => void;
};

const TILT = [
  "none",
  "rotate(-6deg) translateX(-16px)",
  "rotate(7deg) translateX(18px)",
];

function PagerStack({ photos }: { photos: Photo[] }) {
  const [front, setFront] = useState(0);
  const n = photos.length;
  const multi = n > 1;
  return (
    <button
      type="button"
      className="r-pager-stack"
      aria-label={
        multi ? `Photo ${front + 1} of ${n}. Tap for the next photo` : "Photo"
      }
      style={{ cursor: multi ? "pointer" : "default" }}
      onClick={() => multi && setFront((front + 1) % n)}
    >
      {photos.map((photo, k) => {
        const depth = (k - front + n) % n;
        const look = photoLook(photo);
        return (
          <span
            key={k}
            className={`${look.className} r-pager-photo`}
            style={{
              ...look.style,
              zIndex: n - depth,
              transform: TILT[Math.min(depth, 2)],
            }}
          />
        );
      })}
      {multi && (
        <span className="r-pager-which r-tn">
          {front + 1} / {n}
        </span>
      )}
    </button>
  );
}

/**
 * Today's entries as full-screen pages: swipe sideways or use the buttons; tap the stack to see
 * each photo. The screen opens it from an entry card and closes it with `onClose`.
 */
export function EntryPager({ entries, startIndex = 0, onClose }: EntryPagerProps) {
  const track = useRef<HTMLDivElement>(null);
  const [current, setCurrent] = useState(startIndex);

  useEffect(() => {
    const el = track.current;
    if (el) el.scrollLeft = startIndex * el.clientWidth;
  }, [startIndex]);

  const go = (delta: number) => {
    const el = track.current;
    if (el)
      el.scrollTo({ left: (current + delta) * el.clientWidth, behavior: "smooth" });
  };
  const atFirst = current === 0;
  const atLast = current >= entries.length - 1;

  return (
    <div role="dialog" aria-label="Entries for today" className="r-pager">
      <div className="r-pager-handle" aria-hidden="true">
        <span />
      </div>
      <div className="r-pager-head">
        <button
          type="button"
          className="r-pager-close r-press"
          aria-label="Close"
          onClick={onClose}
        >
          <ChevronDownIcon size={20} />
        </button>
        <div className="r-pager-dots" aria-hidden="true">
          {entries.map((e, i) => (
            <span key={e.id} className={i === current ? "is-current" : undefined} />
          ))}
        </div>
        <span className="r-pager-spacer" aria-hidden="true" />
      </div>
      <div
        ref={track}
        className="r-pager-track"
        onScroll={(e) => {
          const el = e.currentTarget;
          const i = Math.round(el.scrollLeft / el.clientWidth);
          if (i !== current) setCurrent(i);
        }}
      >
        {entries.map((entry) => (
          <section key={entry.id} className="r-pager-page">
            <PagerStack photos={entry.photos} />
            <p className="r-kick r-tn">
              {entry.time} · {entry.dateLabel}
            </p>
            <h2 className="r-headline">{entry.name}</h2>
            <p className="r-pager-note">{entry.note}</p>
            <div className="r-pager-chips">
              <Chip>
                {entry.photos.length > 1 ? `${entry.photos.length} photos` : "1 photo"}
              </Chip>
              {entry.gapLabel !== undefined && (
                <Chip tone="soft">{entry.gapLabel}</Chip>
              )}
            </div>
          </section>
        ))}
      </div>
      <div className="r-pager-foot">
        <button
          type="button"
          className="r-pager-step r-pager-step--prev r-press"
          disabled={atFirst}
          onClick={() => go(-1)}
        >
          <ChevronLeftIcon size={18} />
          {atFirst ? "Start" : entries[current - 1]?.name}
        </button>
        <button
          type="button"
          className="r-pager-step r-pager-step--next r-press"
          disabled={atLast}
          onClick={() => go(1)}
        >
          {atLast ? "Latest" : entries[current + 1]?.name}
          <ChevronRightIcon size={18} />
        </button>
      </div>
    </div>
  );
}
