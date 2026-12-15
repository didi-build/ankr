import "../rhythm-base/rhythm.css";
import "../photo-stack/PhotoStack.css";
import "./EntryPager.css";
import { useEffect, useLayoutEffect, useRef, useState, type PointerEvent } from "react";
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
  /**
   * Grow from the tapped card, and slide down like a sheet on close (Didi, 2026-12-15: the
   * shrink back into the card didn't feel right). The cards are the elements with `data-entry-id`
   * in the pager's parent (Timeline sets it). Off in the gallery's still screens.
   */
  animate?: boolean;
  /** The page moved to another entry (the screen hides that entry's card while open). */
  onChange?: (index: number) => void;
  /** Closing started: the screen can bring its nav and the card back while the pager slides away. */
  onClosing?: () => void;
  /** Closing finished: unmount the pager. */
  onClose?: () => void;
};

type Rect = { top: number; left: number; width: number; height: number };

/** Clip to the whole pager, or to a card's rectangle inside it. */
function clipFor(card: Rect | null, box: Rect, radius: number): string {
  if (card === null) return `inset(0px 0px 0px 0px round ${radius}px)`;
  const top = card.top - box.top;
  const left = card.left - box.left;
  const right = box.width - left - card.width;
  const bottom = box.height - top - card.height;
  return `inset(${top}px ${right}px ${bottom}px ${left}px round 14px)`;
}

/** Grow from the card (Rhythm prototype, Today.dc.html), then close as a sheet (rhythm.css sheet curve). */
const GROW_MS = 420;
const CLOSE_MS = 320;
/** A downward drag past this, or a flick, closes; shorter drags spring back. */
const CLOSE_DRAG_PX = 110;
const CLOSE_FLICK_PX_PER_MS = 0.5;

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
export function EntryPager({
  entries,
  startIndex = 0,
  animate = false,
  onChange,
  onClosing,
  onClose,
}: EntryPagerProps) {
  const root = useRef<HTMLDivElement>(null);
  const track = useRef<HTMLDivElement>(null);
  const [current, setCurrent] = useState(startIndex);
  // "card": clipped to a card; "open": full screen; "closing": shrinking back.
  const [phase, setPhase] = useState<"card" | "open" | "closing">(
    animate ? "card" : "open",
  );
  const [drag, setDrag] = useState<{ y: number; live: boolean }>({ y: 0, live: false });
  const pointer = useRef<{ x: number; y: number; t: number; on: boolean } | null>(null);
  // True right after a drag, so the click that ends it doesn't also cycle the photo stack.
  const dragged = useRef(false);
  const closeTimer = useRef<ReturnType<typeof setTimeout>>(undefined);

  /** The card of entry `i` relative to the viewport, or null when it can't be found. */
  const cardRect = (i: number): Rect | null => {
    const id = entries[i]?.id;
    const scope = root.current?.parentElement;
    if (!id || !scope) return null;
    const card = scope.querySelector(`[data-entry-id="${CSS.escape(id)}"]`);
    return card ? card.getBoundingClientRect() : null;
  };
  const box = (): Rect =>
    root.current?.getBoundingClientRect() ?? { top: 0, left: 0, width: 0, height: 0 };

  // The clip is measured from the DOM, so render once more before the first paint.
  const [, setMeasured] = useState(false);
  useLayoutEffect(() => setMeasured(true), []);

  useLayoutEffect(() => {
    const el = track.current;
    if (el) el.scrollLeft = startIndex * el.clientWidth;
  }, [startIndex]);

  // Start clipped to the tapped card, then grow on the next frames.
  useEffect(() => {
    if (phase !== "card") return;
    let second = 0;
    const first = requestAnimationFrame(() => {
      second = requestAnimationFrame(() => setPhase("open"));
    });
    return () => {
      cancelAnimationFrame(first);
      cancelAnimationFrame(second);
    };
  }, [phase]);

  useEffect(() => () => clearTimeout(closeTimer.current), []);

  const close = () => {
    if (phase === "closing") return;
    onClosing?.();
    if (!animate) {
      onClose?.();
      return;
    }
    setPhase("closing");
    closeTimer.current = setTimeout(() => onClose?.(), CLOSE_MS + 20);
  };

  const go = (delta: number) => {
    const el = track.current;
    if (el)
      el.scrollTo({ left: (current + delta) * el.clientWidth, behavior: "smooth" });
  };
  const atFirst = current === 0;
  const atLast = current >= entries.length - 1;

  // Swipe down anywhere closes. The track only pans sideways (touch-action: pan-x), so a vertical
  // drag reaches these handlers. It starts only on a clear downward drag, with the page at its top.
  const onDown = (e: PointerEvent<HTMLDivElement>) => {
    if (phase !== "open" || (e.pointerType === "mouse" && e.button !== 0)) return;
    // Not from the close or step buttons; the photo stack (also a button) may start a drag.
    const button = (e.target as Element).closest("button");
    if (button && !button.classList.contains("r-pager-stack")) return;
    dragged.current = false;
    pointer.current = { x: e.clientX, y: e.clientY, t: performance.now(), on: false };
  };
  const onMove = (e: PointerEvent<HTMLDivElement>) => {
    const p = pointer.current;
    if (!p) return;
    const dx = e.clientX - p.x;
    const dy = e.clientY - p.y;
    if (!p.on) {
      if (Math.abs(dx) > 8 && Math.abs(dx) > Math.abs(dy)) {
        pointer.current = null;
        return;
      }
      if (dy < 8 || Math.abs(dy) < Math.abs(dx)) return;
      const page = (e.target as Element).closest(".r-pager-page");
      if (page && page.scrollTop > 0) {
        pointer.current = null;
        return;
      }
      p.on = true;
      e.currentTarget.setPointerCapture?.(e.pointerId);
    }
    // Past 160 px the pager follows the finger at half speed, so it feels elastic.
    const y = Math.max(0, dy);
    setDrag({ y: y < 160 ? y : 160 + (y - 160) * 0.5, live: true });
  };
  const onUp = () => {
    const p = pointer.current;
    pointer.current = null;
    if (!p?.on) return;
    const speed = drag.y / Math.max(1, performance.now() - p.t);
    setDrag({ y: 0, live: false });
    dragged.current = true;
    if (drag.y > CLOSE_DRAG_PX || speed > CLOSE_FLICK_PX_PER_MS) close();
  };

  const clip =
    phase === "card"
      ? clipFor(cardRect(current), box(), 0)
      : clipFor(null, box(), drag.y > 0 || phase === "closing" ? 28 : 0);
  const transform =
    phase === "closing" ? "translateY(100%)" : `translateY(${drag.y}px)`;
  const style = animate
    ? {
        clipPath: clip,
        WebkitClipPath: clip,
        transform,
        // No transition while placed on the card: measuring it resolves styles, which would
        // otherwise animate from full screen to the card before growing.
        transition:
          phase === "card"
            ? "none"
            : [
                `clip-path ${GROW_MS}ms var(--r-ease-move)`,
                `-webkit-clip-path ${GROW_MS}ms var(--r-ease-move)`,
                phase === "closing"
                  ? `transform ${CLOSE_MS}ms var(--r-ease-sheet)`
                  : `transform ${drag.live ? 0 : 320}ms var(--r-ease-out)`,
              ].join(", "),
      }
    : undefined;

  return (
    <div
      ref={root}
      role="dialog"
      aria-label="Entries for today"
      className={`r-pager${animate ? ` is-${phase}` : ""}`}
      style={style}
      onPointerDown={onDown}
      onPointerMove={onMove}
      onPointerUp={onUp}
      onPointerCancel={onUp}
      onClickCapture={(e) => {
        if (dragged.current) {
          dragged.current = false;
          e.stopPropagation();
          e.preventDefault();
        }
      }}
    >
      <div className="r-pager-body">
        <div className="r-pager-handle" aria-hidden="true">
          <span />
        </div>
        <div className="r-pager-head">
          <button
            type="button"
            className="r-pager-close r-press"
            aria-label="Close"
            onClick={close}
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
            if (i !== current) {
              setCurrent(i);
              onChange?.(i);
            }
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
                  {entry.photos.length > 1
                    ? `${entry.photos.length} photos`
                    : "1 photo"}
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
    </div>
  );
}
