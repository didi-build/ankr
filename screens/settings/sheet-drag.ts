// Drag the Account sheet down to close it (Didi, 2026-12-18). The sheet follows the finger 1:1 and
// the scrim fades with it. Let go past CLOSE_DRAG_PX, or with a downward flick, and it closes;
// otherwise it springs back. The drag starts from the header anywhere, and from the list only while
// the list is scrolled to its top, so scrolling the list up still works.
//
// Touch only (mouse users tap the grip or the scrim). The move uses the CSS `translate` property,
// not `transform`, so it adds to the sheet's slide-in and slide-out, which use `transform`.

import { useEffect, type RefObject } from "react";

/** A downward drag past this closes; shorter drags spring back. */
export const CLOSE_DRAG_PX = 110;
/** A flick faster than this (px per ms) closes, however short. */
export const CLOSE_FLICK_PX_PER_MS = 0.5;
/** Movement before the drag picks a direction. */
const SLOP_PX = 6;
const SPRING_BACK_MS = 260;

/**
 * Whether letting go closes the sheet: `distance` px dragged down, moving at `speed` px per ms
 * (down is positive) when the finger left.
 */
export function closesOnRelease(distance: number, speed: number): boolean {
  if (distance <= 0) return false;
  return distance > CLOSE_DRAG_PX || speed > CLOSE_FLICK_PX_PER_MS;
}

type Drag = {
  x: number;
  y: number;
  /** The last move's time and position, for the flick speed. */
  lastT: number;
  lastY: number;
  speed: number;
  /** Null until the drag picks a direction; false = not ours (a scroll or a sideways swipe). */
  ours: boolean | null;
  fromList: boolean;
  distance: number;
};

/**
 * Wires drag-to-close on `sheet` (its scrolling list is `list`, its scrim `scrim`). Calls `onClose`
 * when a drag ends far or fast enough.
 */
export function useSheetDrag(
  sheet: RefObject<HTMLElement | null>,
  list: RefObject<HTMLElement | null>,
  scrim: RefObject<HTMLElement | null>,
  onClose: (() => void) | undefined,
  enabled: boolean,
): void {
  useEffect(() => {
    const el = sheet.current;
    if (!el || !enabled || !onClose) return;
    let drag: Drag | null = null;

    const place = (y: number, animate: boolean) => {
      const transition = animate
        ? `translate ${SPRING_BACK_MS}ms var(--r-ease-out)`
        : "none";
      el.style.transition = transition;
      el.style.translate = y > 0 ? `0 ${y}px` : "";
      const s = scrim.current;
      if (s) {
        s.style.transition = animate
          ? `opacity ${SPRING_BACK_MS}ms var(--r-ease-out)`
          : "none";
        s.style.opacity = y > 0 ? String(Math.max(0, 1 - y / el.offsetHeight)) : "";
      }
    };

    const onStart = (e: TouchEvent) => {
      drag = null;
      if (e.touches.length !== 1) return;
      const t = e.touches[0]!;
      const target = e.target as Element | null;
      const fromList = !!list.current && !!target && list.current.contains(target);
      const now = performance.now();
      drag = {
        x: t.clientX,
        y: t.clientY,
        lastT: now,
        lastY: t.clientY,
        speed: 0,
        ours: null,
        fromList,
        distance: 0,
      };
    };

    const onMove = (e: TouchEvent) => {
      if (!drag || drag.ours === false) return;
      const t = e.touches[0]!;
      const dx = t.clientX - drag.x;
      const dy = t.clientY - drag.y;
      if (drag.ours === null) {
        if (Math.abs(dx) < SLOP_PX && Math.abs(dy) < SLOP_PX) return;
        const atTop = !drag.fromList || (list.current?.scrollTop ?? 0) <= 0;
        drag.ours = dy > 0 && Math.abs(dy) > Math.abs(dx) && atTop;
        if (!drag.ours) return;
        // Count from here, so the sheet doesn't jump by the slop.
        drag.y = t.clientY;
      }
      e.preventDefault();
      const now = performance.now();
      drag.speed = (t.clientY - drag.lastY) / Math.max(1, now - drag.lastT);
      drag.lastT = now;
      drag.lastY = t.clientY;
      drag.distance = Math.max(0, t.clientY - drag.y);
      place(drag.distance, false);
    };

    const onEnd = () => {
      const d = drag;
      drag = null;
      if (!d?.ours) return;
      // The speed is the last move's, so a slow drag that ends in a flick still closes.
      if (closesOnRelease(d.distance, d.speed)) {
        // Keep the offset: the slide-out (transform) carries on from where the finger left it,
        // and the scrim fades out from where it is.
        el.style.transition = "";
        const s = scrim.current;
        if (s) {
          s.style.transition = "";
          s.style.opacity = "";
        }
        onClose();
      } else {
        place(0, true);
      }
    };

    el.addEventListener("touchstart", onStart, { passive: true });
    el.addEventListener("touchmove", onMove, { passive: false });
    el.addEventListener("touchend", onEnd, { passive: true });
    el.addEventListener("touchcancel", onEnd, { passive: true });
    return () => {
      el.removeEventListener("touchstart", onStart);
      el.removeEventListener("touchmove", onMove);
      el.removeEventListener("touchend", onEnd);
      el.removeEventListener("touchcancel", onEnd);
    };
  }, [sheet, list, scrim, onClose, enabled]);
}
