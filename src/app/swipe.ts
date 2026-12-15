// Swiping sideways on a page moves between Today and Days (Didi, 2026-12-15). The page follows the
// finger a little (a quarter of the drag, at most 48 px) so the swipe feels attached; past the
// threshold it hands over to the tab transition, whose exit starts from where the finger left the
// page. Shorter or mostly vertical drags spring back and leave scrolling alone.
//
// Touch only (a phone gesture). A swipe that starts inside something that scrolls sideways (the
// entry pager, a photo strip, the review stack) belongs to that element, not to the page.

import { useRef, useState, type CSSProperties, type TouchEvent } from "react";
import { swipeTarget } from "./transitions.ts";

/** A swipe counts past this distance, or past `FLICK_PX` within `FLICK_MS`. */
const SWIPE_PX = 90;
const FLICK_PX = 40;
const FLICK_MS = 250;
const FOLLOW = 0.25;
const MAX_FOLLOW_PX = 48;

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

export function usePageSwipe(
  pathname: string,
  enabled: boolean,
  go: (path: string) => void,
): {
  /** For the page under the finger. */
  style: CSSProperties | undefined;
  /** For that page while it exits after a swipe: its exit starts where the finger left it. */
  leaving: { from: string; style: CSSProperties } | null;
  handlers: {
    onTouchStart: (e: TouchEvent<HTMLElement>) => void;
    onTouchMove: (e: TouchEvent<HTMLElement>) => void;
    onTouchEnd: (e: TouchEvent<HTMLElement>) => void;
    onTouchCancel: () => void;
  };
} {
  const start = useRef<{
    x: number;
    y: number;
    t: number;
    sideways: boolean | null;
  } | null>(null);
  const [dx, setDx] = useState(0);
  const [dragging, setDragging] = useState(false);
  const [leaving, setLeaving] = useState<{ from: string; style: CSSProperties } | null>(
    null,
  );

  const reset = () => {
    start.current = null;
    setDragging(false);
    setDx(0);
  };

  const handlers = {
    onTouchStart: (e: TouchEvent<HTMLElement>) => {
      const touch = e.touches[0];
      if (!enabled || e.touches.length !== 1 || !touch) return;
      if (ownsSideways(e.target as Element, e.currentTarget)) return;
      start.current = {
        x: touch.clientX,
        y: touch.clientY,
        t: performance.now(),
        sideways: null,
      };
    },
    onTouchMove: (e: TouchEvent<HTMLElement>) => {
      const s = start.current;
      const touch = e.touches[0];
      if (!s || !touch) return;
      const x = touch.clientX - s.x;
      const y = touch.clientY - s.y;
      if (s.sideways === null) {
        if (Math.abs(x) < 10 && Math.abs(y) < 10) return;
        // Decide once: mostly sideways is a swipe, anything else is a scroll.
        s.sideways = Math.abs(x) > Math.abs(y) * 1.5;
        if (!s.sideways) {
          start.current = null;
          return;
        }
      }
      if (!swipeTarget(pathname, x < 0 ? "left" : "right")) return;
      setDragging(true);
      setDx(Math.max(-MAX_FOLLOW_PX, Math.min(MAX_FOLLOW_PX, x * FOLLOW)));
    },
    onTouchEnd: (e: TouchEvent<HTMLElement>) => {
      const s = start.current;
      const touch = e.changedTouches[0];
      if (!s?.sideways || !touch) {
        reset();
        return;
      }
      const x = touch.clientX - s.x;
      const fast = performance.now() - s.t < FLICK_MS && Math.abs(x) > FLICK_PX;
      const to = swipeTarget(pathname, x < 0 ? "left" : "right");
      start.current = null;
      setDragging(false);
      if (to && (Math.abs(x) > SWIPE_PX || fast)) {
        setLeaving({ from: pathname, style: { transform: `translateX(${dx}px)` } });
        setDx(0);
        go(to);
      } else setDx(0);
    },
    onTouchCancel: reset,
  };

  const style: CSSProperties | undefined =
    dx === 0 && !dragging
      ? undefined
      : {
          transform: `translateX(${dx}px)`,
          transition: dragging
            ? "none"
            : "transform 260ms cubic-bezier(0.23, 1, 0.32, 1)",
        };
  return { style, leaving, handlers };
}
