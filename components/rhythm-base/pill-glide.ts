// Tap pill glide (Didi, 2026-12-17): when the selection moves, the white pill under it glides to
// the tapped item and stretches on the way. The edge facing the target leaves first; the far edge
// follows a beat later, so the pill reaches out, then pulls its tail in. Used by the bottom nav and
// the Photos / Trends switch.
//
// The pill keeps its CSS size and resting place; this only moves it (transform) and, while it
// travels, widens it (width) so its round ends stay round. A scaleX stretch would squash them.
// The edge timing is pure (`glideEdges`) and unit-tested.

import { useLayoutEffect, useRef, type RefObject } from "react";

/** The leading edge's travel time. */
export const GLIDE_LEAD_MS = 240;
/** How long the trailing edge waits before it follows. Total glide: lead + lag. */
export const GLIDE_LAG_MS = 70;

/** Ease-out (0.23, 1, 0.32, 1), the app's enter curve, sampled as a cubic Bézier. */
function easeOut(t: number): number {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  // Solve x(u) = t for u by bisection, then return y(u). Cheap enough for a 300 ms animation.
  const [x1, y1, x2, y2] = [0.23, 1, 0.32, 1];
  const bez = (u: number, a: number, b: number) =>
    3 * a * u * (1 - u) ** 2 + 3 * b * u * u * (1 - u) + u ** 3;
  let lo = 0;
  let hi = 1;
  for (let i = 0; i < 20; i++) {
    const mid = (lo + hi) / 2;
    if (bez(mid, x1, x2) < t) lo = mid;
    else hi = mid;
  }
  return bez((lo + hi) / 2, y1, y2);
}

/** A pill's left and right edges, in px from its resting origin. */
export type Edges = { left: number; right: number };

/**
 * Where the pill's edges are `elapsed` ms into a glide from `from` to `to`. The edge on the side
 * of travel leads; the other starts GLIDE_LAG_MS later. Both arrive with the same ease-out.
 */
export function glideEdges(from: Edges, to: Edges, elapsed: number): Edges {
  const lead = easeOut(elapsed / GLIDE_LEAD_MS);
  const trail = easeOut((elapsed - GLIDE_LAG_MS) / GLIDE_LEAD_MS);
  const rightward = to.left >= from.left;
  const pl = rightward ? trail : lead;
  const pr = rightward ? lead : trail;
  return {
    left: from.left + (to.left - from.left) * pl,
    right: from.right + (to.right - from.right) * pr,
  };
}

/** True once a glide that started `elapsed` ms ago has landed. */
export function glideDone(elapsed: number): boolean {
  return elapsed >= GLIDE_LEAD_MS + GLIDE_LAG_MS;
}

function reducedMotion(): boolean {
  return (
    typeof window !== "undefined" &&
    window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true
  );
}

/**
 * Glides `pill` to slot `index`. `offsetOf(index, pill)` gives a slot's offset in px from the
 * pill's resting origin. The pill must have no CSS transition on transform or width.
 */
export function usePillGlide(
  pill: RefObject<HTMLElement | null>,
  index: number,
  offsetOf: (index: number, pill: HTMLElement) => number,
): void {
  const shown = useRef<{ index: number; edges: Edges | null }>({
    index,
    edges: null,
  });
  const frame = useRef(0);

  useLayoutEffect(() => {
    const el = pill.current;
    if (!el) return;
    // Measure the pill at its own CSS width, not a mid-glide stretch.
    el.style.width = "";
    const width = el.offsetWidth;
    const at = (i: number): Edges => {
      const left = offsetOf(i, el);
      return { left, right: left + width };
    };
    const place = (e: Edges) => {
      el.style.transform = `translateX(${e.left}px)`;
      el.style.width = `${e.right - e.left}px`;
    };
    const rest = (i: number) => {
      el.style.transform = `translateX(${offsetOf(i, el)}px)`;
      el.style.width = "";
      shown.current = { index: i, edges: null };
    };

    if (index === shown.current.index && shown.current.edges === null) {
      rest(index);
      return;
    }
    cancelAnimationFrame(frame.current);
    if (reducedMotion()) {
      rest(index);
      return;
    }
    // Start from wherever the pill is now, mid-glide included.
    const from = shown.current.edges ?? at(shown.current.index);
    const to = at(index);
    const start = performance.now();
    place(from);
    const step = (now: number) => {
      const elapsed = now - start;
      if (glideDone(elapsed)) {
        rest(index);
        return;
      }
      const e = glideEdges(from, to, elapsed);
      shown.current = { index, edges: e };
      place(e);
      frame.current = requestAnimationFrame(step);
    };
    shown.current = { index, edges: from };
    frame.current = requestAnimationFrame(step);
    // offsetOf is read fresh on each change; it is a layout rule, not state.
  }, [index, pill]);

  // Keep the resting place right when the track changes size (a percent-wide switch on rotation).
  useLayoutEffect(() => {
    const el = pill.current;
    const track = el?.parentElement;
    if (!el || !track || typeof ResizeObserver === "undefined") return;
    const observer = new ResizeObserver(() => {
      if (shown.current.edges !== null) return;
      el.style.transform = `translateX(${offsetOf(shown.current.index, el)}px)`;
    });
    observer.observe(track);
    return () => {
      observer.disconnect();
      cancelAnimationFrame(frame.current);
    };
    // Set up once per pill; offsetOf is a layout rule, not state.
  }, [pill]);
}
