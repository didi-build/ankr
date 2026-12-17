// Rubber band past the edge (Didi, 2026-12-17). Pulling a list past its top or bottom stretches it
// a little, with growing resistance, and it springs back on release. Phones' own browsers only do
// this (or a glow) for the whole page, and the app's page never scrolls: each screen scrolls its
// own list, so the app draws the stretch itself.
//
// Touch only. The stretch moves the list's content (a CSS variable read by `.rb-band > *` in
// app.css); the list itself stays put, so the content slides under the screen's header and is
// clipped there. Mostly sideways drags are left to the page swipe (./swipe.ts). A fling that hits
// the edge at speed does not bounce: only a finger pulling past the edge stretches.
//
// The resistance maths is pure (`rubberBand`) and unit-tested.

import { useEffect } from "react";

/** The screens' scrolling lists that stretch. */
export const RUBBER_BAND_LISTS = ".r-today-main, .r-days-main, .r-settings-main";

/** How hard the band pulls back: lower is stiffer (UIKit's constant). */
const RESISTANCE = 0.55;
/** The spring back after release. */
const RELEASE_MS = 420;
/** Movement before the drag picks a direction. */
const SLOP_PX = 6;

/**
 * How far the content moves for a finger `distance` px past the edge, on a list `dimension` px
 * tall. Starts at about half the finger's travel and never reaches `dimension`.
 */
export function rubberBand(distance: number, dimension: number): number {
  if (dimension <= 0) return 0;
  const sign = Math.sign(distance);
  const d = Math.abs(distance);
  return sign * (1 - 1 / ((d * RESISTANCE) / dimension + 1)) * dimension;
}

function reducedMotion(): boolean {
  return window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;
}

type Drag = {
  list: HTMLElement;
  startX: number;
  startY: number;
  lastY: number;
  /** Decided once the finger has moved SLOP_PX: vertical drags may stretch, sideways never. */
  axis: "x" | "y" | null;
  /** Where the finger was when the list hit its edge; null while it is not stretching. */
  anchorY: number | null;
  /** Which edge it is stretching past. */
  edge: "top" | "bottom";
};

/**
 * While mounted, stretches the lists matching `selector` when pulled past an edge. Listens on the
 * document, so lists that mount later (pages, placeholders) are covered without wiring each one.
 */
export function useRubberBand(selector: string = RUBBER_BAND_LISTS): void {
  useEffect(() => {
    const el = document;
    let drag: Drag | null = null;

    const setOffset = (list: HTMLElement, px: number) => {
      list.style.setProperty("--rb-y", `${px.toFixed(1)}px`);
    };
    const release = (list: HTMLElement) => {
      list.classList.add("rb-release");
      setOffset(list, 0);
      window.setTimeout(() => {
        // A new pull may have started on the same list in the meantime.
        if (drag?.list === list && drag.anchorY !== null) return;
        list.classList.remove("rb-band", "rb-release");
        list.style.removeProperty("--rb-y");
      }, RELEASE_MS);
    };

    const onStart = (e: TouchEvent) => {
      if (e.touches.length !== 1 || reducedMotion()) {
        drag = null;
        return;
      }
      const list = (e.target as Element | null)?.closest?.(selector);
      if (!(list instanceof HTMLElement)) {
        drag = null;
        return;
      }
      const t = e.touches[0]!;
      drag = {
        list,
        startX: t.clientX,
        startY: t.clientY,
        lastY: t.clientY,
        axis: null,
        anchorY: null,
        edge: "top",
      };
    };

    const onMove = (e: TouchEvent) => {
      if (!drag) return;
      const t = e.touches[0];
      if (!t) return;
      const { list } = drag;
      if (drag.axis === null) {
        const dx = Math.abs(t.clientX - drag.startX);
        const dy = Math.abs(t.clientY - drag.startY);
        if (Math.max(dx, dy) < SLOP_PX) return;
        drag.axis = dy > dx ? "y" : "x";
      }
      if (drag.axis !== "y") return;
      const y = t.clientY;
      if (drag.anchorY === null) {
        const atTop = list.scrollTop <= 0;
        const atBottom = list.scrollTop + list.clientHeight >= list.scrollHeight - 1;
        const pullingDown = y > drag.lastY;
        const pullingUp = y < drag.lastY;
        if ((atTop && pullingDown) || (atBottom && pullingUp)) {
          drag.anchorY = drag.lastY;
          drag.edge = pullingDown ? "top" : "bottom";
          list.classList.remove("rb-release");
          list.classList.add("rb-band");
        }
      }
      if (drag.anchorY !== null) {
        const past = y - drag.anchorY;
        // Back over the edge: let the list scroll normally again.
        if (drag.edge === "top" ? past <= 0 : past >= 0) {
          drag.anchorY = null;
          setOffset(list, 0);
        } else {
          // The stretch, not a scroll: keep the browser from also moving the list.
          if (e.cancelable) e.preventDefault();
          setOffset(list, rubberBand(past, list.clientHeight));
        }
      }
      drag.lastY = y;
    };

    const onEnd = () => {
      if (drag && drag.list.classList.contains("rb-band")) {
        const { list } = drag;
        drag = null;
        release(list);
      }
      drag = null;
    };

    el.addEventListener("touchstart", onStart, { passive: true });
    // Not passive: while stretching, the move must not scroll the list as well.
    el.addEventListener("touchmove", onMove, { passive: false });
    el.addEventListener("touchend", onEnd, { passive: true });
    el.addEventListener("touchcancel", onEnd, { passive: true });
    return () => {
      el.removeEventListener("touchstart", onStart);
      el.removeEventListener("touchmove", onMove);
      el.removeEventListener("touchend", onEnd);
      el.removeEventListener("touchcancel", onEnd);
    };
  }, [selector]);
}
