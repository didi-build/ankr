// Rubber band past the edge, and pull to refresh (Didi, 2026-12-17). Pulling a list past its top or
// bottom stretches it a little, with growing resistance, and it springs back on release. Phones'
// own browsers only do this (or a glow) for the whole page, and the app's page never scrolls: each
// screen scrolls its own list, so the app draws the stretch itself.
//
// Pulling down from the top far enough (REFRESH_AT_PX) arms a refresh: a small arrow fades in above
// the content and turns as the pull grows. Let go while armed and the content rests a little lower
// with the arrow spinning while `onRefresh` runs, then springs back.
//
// Touch only. The stretch moves the list's content with the CSS `translate` property (set through
// `--rb-y` by `.rb-band > *` in app.css), not `transform`, so it adds to entry animations such as
// `.r-rise` that hold a transform (why Looking back > Photos did not stretch at first). The list
// itself stays put, so the content slides under the screen's header and is clipped there. Mostly
// sideways drags are left to the page swipe (./swipe.ts). A fling that hits the edge at speed does
// not bounce: only a finger pulling past the edge stretches.
//
// The resistance maths and the refresh threshold are pure (`rubberBand`, `refreshProgress`) and
// unit-tested.

import { useEffect, useRef } from "react";

/** The screens' scrolling lists that stretch (and refresh from the top). */
export const RUBBER_BAND_LISTS = ".r-today-main, .r-days-main, .r-settings-main";

/** How hard the band pulls back: lower is stiffer (UIKit's constant). */
const RESISTANCE = 0.55;
/** The spring back after release. */
const RELEASE_MS = 420;
/** Movement before the drag picks a direction. */
const SLOP_PX = 6;
/** How far the content must move down (not the finger) to arm a refresh. */
export const REFRESH_AT_PX = 72;
/** Where the content rests while a refresh runs. */
const REFRESH_HOLD_PX = 52;
/** A refresh shows for at least this long, so a fast answer still reads as "done". */
const REFRESH_MIN_MS = 600;
/** A refresh that hangs (no network) lets go after this long. */
const REFRESH_MAX_MS = 10_000;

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

/** How far toward a refresh a top pull that moved the content `offset` px is, from 0 to 1. */
export function refreshProgress(offset: number): number {
  if (offset <= 0) return 0;
  return Math.min(1, offset / REFRESH_AT_PX);
}

function reducedMotion(): boolean {
  return window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;
}

const wait = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

/** The refresh arrow: a circular arrow in the accent colour, added to a list while it is pulled. */
function makeIndicator(): HTMLElement {
  const el = document.createElement("div");
  el.className = "rb-refresh";
  el.setAttribute("aria-hidden", "true");
  el.innerHTML =
    '<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" ' +
    'stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">' +
    '<path d="M20 12a8 8 0 1 1-2.34-5.66"/><path d="M20 4v4.5h-4.5"/></svg>';
  return el;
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
  /** The content's offset now, in px. */
  offset: number;
};

/**
 * While mounted, stretches the lists matching `selector` when pulled past an edge, and runs
 * `onRefresh` when one is pulled down far enough from the top. Listens on the document, so lists
 * that mount later (pages, placeholders) are covered without wiring each one.
 */
export function useRubberBand(
  onRefresh?: () => Promise<void>,
  selector: string = RUBBER_BAND_LISTS,
): void {
  const refreshRef = useRef(onRefresh);
  refreshRef.current = onRefresh;

  useEffect(() => {
    let drag: Drag | null = null;
    /** Lists holding still for a refresh; a pull on one waits until it is done. */
    const refreshing = new Set<HTMLElement>();

    const setOffset = (list: HTMLElement, px: number) => {
      list.style.setProperty("--rb-y", `${px.toFixed(1)}px`);
    };
    const indicatorOf = (list: HTMLElement, create: boolean): HTMLElement | null => {
      let el = list.querySelector<HTMLElement>(":scope > .rb-refresh");
      if (!el && create) {
        el = makeIndicator();
        list.prepend(el);
      }
      return el;
    };
    const showProgress = (list: HTMLElement, offset: number) => {
      const progress = refreshProgress(offset);
      const el = indicatorOf(list, progress > 0);
      if (!el) return;
      el.style.opacity = String(progress);
      el.style.rotate = `${Math.round(progress * 270)}deg`;
      el.classList.toggle("is-armed", progress >= 1);
    };
    const release = (list: HTMLElement) => {
      list.classList.add("rb-release");
      setOffset(list, 0);
      const indicator = indicatorOf(list, false);
      if (indicator) {
        indicator.classList.remove("is-armed");
        indicator.style.opacity = "0";
      }
      window.setTimeout(() => {
        // A new pull may have started on the same list in the meantime.
        if (drag?.list === list && drag.anchorY !== null) return;
        if (refreshing.has(list)) return;
        list.classList.remove("rb-band", "rb-release");
        list.style.removeProperty("--rb-y");
        indicatorOf(list, false)?.remove();
      }, RELEASE_MS);
    };
    const refresh = async (list: HTMLElement, run: () => Promise<void>) => {
      refreshing.add(list);
      list.classList.add("rb-release");
      setOffset(list, REFRESH_HOLD_PX);
      indicatorOf(list, true)?.classList.add("is-spinning");
      try {
        await Promise.all([
          Promise.race([run(), wait(REFRESH_MAX_MS)]).catch(() => undefined),
          wait(REFRESH_MIN_MS),
        ]);
      } finally {
        refreshing.delete(list);
        indicatorOf(list, false)?.classList.remove("is-spinning");
        release(list);
      }
    };

    const onStart = (e: TouchEvent) => {
      drag = null;
      if (e.touches.length !== 1 || reducedMotion()) return;
      const list = (e.target as Element | null)?.closest?.(selector);
      if (!(list instanceof HTMLElement) || refreshing.has(list)) return;
      const t = e.touches[0]!;
      drag = {
        list,
        startX: t.clientX,
        startY: t.clientY,
        lastY: t.clientY,
        axis: null,
        anchorY: null,
        edge: "top",
        offset: 0,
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
          drag.offset = 0;
          setOffset(list, 0);
          showProgress(list, 0);
        } else {
          // The stretch, not a scroll: keep the browser from also moving the list.
          if (e.cancelable) e.preventDefault();
          drag.offset = rubberBand(past, list.clientHeight);
          setOffset(list, drag.offset);
          if (drag.edge === "top" && refreshRef.current)
            showProgress(list, drag.offset);
        }
      }
      drag.lastY = y;
    };

    const onEnd = () => {
      const ended = drag;
      drag = null;
      if (!ended || !ended.list.classList.contains("rb-band")) return;
      const run = refreshRef.current;
      const armed =
        ended.anchorY !== null &&
        ended.edge === "top" &&
        refreshProgress(ended.offset) >= 1;
      if (armed && run) void refresh(ended.list, run);
      else release(ended.list);
    };

    document.addEventListener("touchstart", onStart, { passive: true });
    // Not passive: while stretching, the move must not scroll the list as well.
    document.addEventListener("touchmove", onMove, { passive: false });
    document.addEventListener("touchend", onEnd, { passive: true });
    document.addEventListener("touchcancel", onEnd, { passive: true });
    return () => {
      document.removeEventListener("touchstart", onStart);
      document.removeEventListener("touchmove", onMove);
      document.removeEventListener("touchend", onEnd);
      document.removeEventListener("touchcancel", onEnd);
    };
  }, [selector]);
}
