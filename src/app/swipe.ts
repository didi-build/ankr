// Swiping sideways on a page moves between Today and Days (Didi, 2026-12-15). The page follows the
// finger one to one, with the neighbouring page coming in beside it; on release both snap into
// place, either onto the new page (past a third of the width, or a flick) or back. Pages blur as
// they move away from the centre and sharpen as they arrive.
//
// Touch only (a phone gesture). A drag that starts inside something that scrolls sideways (the
// entry pager, a photo strip, the review stack) belongs to that element. Mostly vertical drags are
// left to scrolling. The maths is pure (`swipeLayout`, `swipeCommits`) and unit-tested.

import {
  useEffect,
  useRef,
  useState,
  type CSSProperties,
  type TouchEvent,
} from "react";
import { swipeTarget } from "./transitions.ts";

/** How long the snap takes after release. */
export const SNAP_MS = 280;
const SNAP_EASE = "cubic-bezier(0.23, 1, 0.32, 1)";
/** The most blur a page gets, at a full page away. */
const MAX_BLUR_PX = 8;
/** A flick commits however short: this fast, in px per ms. */
const FLICK_SPEED = 0.5;

/** Where both pages sit for a drag of `dx` on a page `width` wide. */
export function swipeLayout(
  dx: number,
  width: number,
): { current: CSSProperties; next: CSSProperties } {
  const progress = width > 0 ? Math.min(1, Math.abs(dx) / width) : 0;
  const side = dx < 0 ? 1 : -1;
  return {
    current: {
      transform: `translateX(${dx}px)`,
      filter: `blur(${(progress * MAX_BLUR_PX).toFixed(2)}px)`,
      opacity: 1 - progress * 0.4,
    },
    next: {
      transform: `translateX(${dx + side * width}px)`,
      filter: `blur(${((1 - progress) * MAX_BLUR_PX).toFixed(2)}px)`,
      opacity: 0.6 + progress * 0.4,
    },
  };
}

/** Whether letting go after a drag of `dx` (moving at `speed` px/ms) lands on the next page. */
export function swipeCommits(dx: number, width: number, speed: number): boolean {
  if (Math.abs(dx) > width / 3) return true;
  return (
    Math.abs(dx) > 24 &&
    Math.abs(speed) > FLICK_SPEED &&
    Math.sign(speed) === Math.sign(dx)
  );
}

/** True when `el` or an ancestor below `stop` scrolls sideways or opts out with data-no-swipe. */
function ownsSideways(el: Element | null, stop: Element): boolean {
  for (let node = el; node && node !== stop; node = node.parentElement) {
    if (node.hasAttribute("data-no-swipe")) return true;
    const overflow = getComputedStyle(node).overflowX;
    if (
      (overflow === "auto" || overflow === "scroll") &&
      node.scrollWidth > node.clientWidth
    )
      return true;
  }
  return false;
}

export type Swipe = {
  /** The page coming in, while a drag or its snap is under way. */
  next: string | null;
  /** The page a released swipe is landing on (the nav can move to it while the pages snap). */
  landing: string | null;
  /** Styles for the page under the finger and for the one coming in. */
  currentStyle: CSSProperties | undefined;
  nextStyle: CSSProperties | undefined;
  handlers: {
    onTouchStart: (e: TouchEvent<HTMLElement>) => void;
    onTouchMove: (e: TouchEvent<HTMLElement>) => void;
    onTouchEnd: (e: TouchEvent<HTMLElement>) => void;
    onTouchCancel: () => void;
  };
};

type Drag = {
  next: string;
  dx: number;
  width: number;
  /** "drag": following the finger; "commit" / "back": snapping after release. */
  phase: "drag" | "commit" | "back";
};

/**
 * `arrive(path)` is called once the snap onto `path` has finished: the shell then makes it the
 * current page without playing another transition.
 */
export function usePageSwipe(
  pathname: string,
  enabled: boolean,
  arrive: (path: string) => void,
): Swipe {
  const start = useRef<{
    x: number;
    y: number;
    sideways: boolean | null;
    lastX: number;
    lastT: number;
    speed: number;
  } | null>(null);
  const [drag, setDrag] = useState<Drag | null>(null);
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(timer.current), []);

  const settle = (d: Drag, commit: boolean) => {
    const end = commit ? (d.dx < 0 ? -d.width : d.width) : 0;
    setDrag({ ...d, dx: end, phase: commit ? "commit" : "back" });
    // On a commit the drag stays until the router has moved to the new page (it may update later
    // than this, in a transition), so the incoming page is never unmounted in between.
    timer.current = setTimeout(
      () => (commit ? arrive(d.next) : setDrag(null)),
      SNAP_MS,
    );
  };

  const handlers = {
    onTouchStart: (e: TouchEvent<HTMLElement>) => {
      const touch = e.touches[0];
      if (!enabled || drag !== null || e.touches.length !== 1 || !touch) return;
      if (ownsSideways(e.target as Element, e.currentTarget)) return;
      const now = performance.now();
      start.current = {
        x: touch.clientX,
        y: touch.clientY,
        sideways: null,
        lastX: touch.clientX,
        lastT: now,
        speed: 0,
      };
    },
    onTouchMove: (e: TouchEvent<HTMLElement>) => {
      const s = start.current;
      const touch = e.touches[0];
      if (!s || !touch) return;
      const dx = touch.clientX - s.x;
      const dy = touch.clientY - s.y;
      if (s.sideways === null) {
        if (Math.abs(dx) < 10 && Math.abs(dy) < 10) return;
        // Decide once: mostly sideways is a swipe, anything else is a scroll.
        s.sideways = Math.abs(dx) > Math.abs(dy) * 1.2;
        if (!s.sideways) {
          start.current = null;
          return;
        }
      }
      const now = performance.now();
      s.speed = (touch.clientX - s.lastX) / Math.max(1, now - s.lastT);
      s.lastX = touch.clientX;
      s.lastT = now;
      const next = swipeTarget(pathname, dx < 0 ? "left" : "right");
      const width = e.currentTarget.clientWidth;
      // Toward a side with no page: a little give, then it stops.
      const x = next ? dx : Math.sign(dx) * Math.min(24, Math.abs(dx) * 0.2);
      setDrag({ next: next ?? pathname, dx: x, width, phase: "drag" });
    },
    onTouchEnd: () => {
      const s = start.current;
      start.current = null;
      if (!s?.sideways || drag === null) return;
      const commit =
        drag.next !== pathname && swipeCommits(drag.dx, drag.width, s.speed);
      settle(drag, commit);
    },
    onTouchCancel: () => {
      start.current = null;
      if (drag?.phase === "drag") settle(drag, false);
    },
  };

  // Arrived: the router now shows the page the swipe landed on.
  useEffect(() => {
    setDrag((d) => (d !== null && d.next === pathname ? null : d));
  }, [pathname]);

  if (drag === null || (drag.phase === "commit" && drag.next === pathname)) {
    return {
      next: null,
      landing: null,
      currentStyle: undefined,
      nextStyle: undefined,
      handlers,
    };
  }
  const layout = swipeLayout(drag.dx, drag.width);
  const transition =
    drag.phase === "drag"
      ? "none"
      : `transform ${SNAP_MS}ms ${SNAP_EASE}, filter ${SNAP_MS}ms ${SNAP_EASE}, opacity ${SNAP_MS}ms ${SNAP_EASE}`;
  const showsNext = drag.next !== pathname;
  return {
    next: showsNext ? drag.next : null,
    landing: drag.phase === "commit" ? drag.next : null,
    currentStyle: { ...layout.current, transition, zIndex: 2 },
    nextStyle: showsNext ? { ...layout.next, transition, zIndex: 1 } : undefined,
    handlers,
  };
}
