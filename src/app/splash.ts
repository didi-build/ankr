// The splash (ADR 0024, Didi's pick 2026-12-17: "Drop and settle"). index.html draws it before any
// script runs: a Sea glass screen, the anchor dropping on its rope and settling, "Ankr / Anchor your
// day" fading in. This module is the tide: the warm ground rises from the bottom, uncovering the
// first screen underneath, and how high it has risen IS the loading progress. When it reaches the
// top the splash is gone and the screen is already there. There is no timed exit.
//
// Progress comes from real steps, not a timer: the page has drawn (CSS creeps the tide a little
// before this code arrives), the app's code is running, the fonts are in, and the first screen
// has what it needs (`useSplashReady`). Between steps the tide keeps creeping, so it never stops,
// and it always glides: a critically damped follow (`followTide`) means no jumps when a step lands.
//
// The maths is pure and unit-tested; `startSplash` wires it to the page.

import { useEffect } from "react";

/** The anchor's drop (index.html, `sp-drop`): the tide never moves before it has landed. */
export const ANCHOR_LANDS_MS = 650;
/** If the first screen never says it is ready (offline, a hung request), show it anyway. */
export const GIVE_UP_MS = 8000;
/** How quickly the tide follows its goal while loading, and for the last stretch once ready. */
const FOLLOW_LOADING_S = 0.55;
const FOLLOW_FINISH_S = 0.22;
/** The highest the tide creeps before the first screen is ready. */
const CREEP_CEILING = 0.88;
/** How long the creep takes to cover most of the way to its ceiling. */
const CREEP_MS = 2600;
/** The status bar's colour once the splash is gone (index.html starts it at Sea glass). */
const APP_THEME = "#F4F4F2";

/** The loading steps that have happened so far. */
export type TideSteps = {
  appRunning: boolean;
  fontsReady: boolean;
  screenReady: boolean;
};

/**
 * Where the tide is heading (0 = bottom, 1 = top) `sinceStartMs` after this code started. Each step
 * raises the floor it creeps from; the creep slows as it nears its ceiling, so it never arrives
 * before the screen is ready. Once ready, the goal is the top.
 */
export function tideGoal(steps: TideSteps, sinceStartMs: number): number {
  if (steps.screenReady && steps.fontsReady) return 1;
  const floor = steps.fontsReady ? 0.55 : steps.appRunning ? 0.35 : 0.2;
  const creep = 1 - Math.exp(-Math.max(0, sinceStartMs) / CREEP_MS);
  return floor + (CREEP_CEILING - floor) * creep;
}

/** The tide's height and speed. */
export type Tide = { level: number; speed: number };

/**
 * One frame of a critically damped follow toward `goal` (Game Programming Gems 4, "smooth damp"):
 * it accelerates and decelerates smoothly however the goal moves, never overshoots, and never goes
 * down (water does not fall back while loading).
 */
export function followTide(
  tide: Tide,
  goal: number,
  smoothTimeS: number,
  dtS: number,
): Tide {
  const omega = 2 / smoothTimeS;
  const x = omega * dtS;
  const decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x);
  const change = tide.level - goal;
  const temp = (tide.speed + omega * change) * dtS;
  let speed = (tide.speed - omega * temp) * decay;
  let level = goal + (change + temp) * decay;
  // No overshoot past the goal.
  if (goal - tide.level > 0 === level > goal) {
    level = goal;
    speed = 0;
  }
  if (level < tide.level) {
    level = tide.level;
    speed = 0;
  }
  return { level, speed };
}

/** What `startSplash` needs from the page; a fake in tests. */
export type SplashHost = {
  /** Milliseconds since the page started loading (performance.now()). */
  now(): number;
  frame(callback: () => void): void;
  /** The tide height the page's CSS has reached before this code ran (0 to 1). */
  cssTide(): number;
  /** Stops the CSS creep and sets the tide from here on. */
  setTide(level: number): void;
  reducedMotion(): boolean;
  fontsReady: Promise<unknown>;
  /** Removes the splash (with a short fade when `fade`) and restores the app's theme colour. */
  finish(fade: boolean): void;
};

export type SplashControl = {
  /** The first screen has what it needs. */
  screenReady(): void;
  /** Stop waiting for anything (offline, a hung request or font): finish the tide now. */
  giveUp(): void;
};

/** Runs the tide until the splash is gone. */
export function startSplash(host: SplashHost): SplashControl {
  const started = host.now();
  const steps: TideSteps = { appRunning: true, fontsReady: false, screenReady: false };
  let tide: Tide = { level: Math.min(1, Math.max(0, host.cssTide())), speed: 0 };
  let last = started;
  let done = false;
  let ticking = false;

  const end = () => {
    if (done) return;
    done = true;
    host.finish(host.reducedMotion());
  };
  const tick = () => {
    if (done) return;
    const now = host.now();
    const dt = Math.min(0.05, Math.max(0, (now - last) / 1000));
    last = now;
    const ready = steps.screenReady && steps.fontsReady;
    // Reduced motion: everything stays still, and the splash fades out once ready.
    if (host.reducedMotion()) {
      if (ready) return end();
      return host.frame(tick);
    }
    // Hold still until the anchor has landed (measured from the page's start, not this code's).
    if (now >= ANCHOR_LANDS_MS) {
      const goal = tideGoal(steps, now - started);
      tide = followTide(tide, goal, ready ? FOLLOW_FINISH_S : FOLLOW_LOADING_S, dt);
      if (ready && tide.level > 0.998) {
        host.setTide(1);
        return end();
      }
      host.setTide(tide.level);
    }
    host.frame(tick);
  };
  const run = () => {
    if (ticking || done) return;
    ticking = true;
    host.frame(tick);
  };

  void host.fontsReady.then(
    () => (steps.fontsReady = true),
    () => (steps.fontsReady = true),
  );
  run();
  return {
    screenReady() {
      steps.screenReady = true;
    },
    giveUp() {
      steps.screenReady = true;
      steps.fontsReady = true;
    },
  };
}

/** The splash on this page, if index.html drew one and it is still showing. */
let current: SplashControl | null = null;
const giveUp: { timer?: ReturnType<typeof setTimeout> } = {};

/** Starts the tide on index.html's `#splash`. Does nothing on pages without one. */
export function startPageSplash(doc: Document): void {
  const el = doc.getElementById("splash");
  if (!el) return;
  const theme = doc.querySelector<HTMLMetaElement>('meta[name="theme-color"]');
  const motion = window.matchMedia?.("(prefers-reduced-motion: reduce)");
  current = startSplash({
    now: () => performance.now(),
    frame: (callback) => requestAnimationFrame(callback),
    cssTide: () =>
      Number.parseFloat(getComputedStyle(el).getPropertyValue("--tide")) || 0,
    setTide(level) {
      el.style.animation = "none";
      el.style.setProperty("--tide", level.toFixed(4));
    },
    reducedMotion: () => motion?.matches === true,
    fontsReady: doc.fonts?.ready ?? Promise.resolve(),
    finish(fade) {
      current = null;
      clearTimeout(giveUp.timer);
      theme?.setAttribute("content", APP_THEME);
      if (!fade) return el.remove();
      el.classList.add("is-leaving");
      setTimeout(() => el.remove(), 200);
    },
  });
  giveUp.timer = setTimeout(() => current?.giveUp(), GIVE_UP_MS);
}

/**
 * Called by each first screen: the splash may leave once `ready` (Today and Days: their data has
 * arrived or failed; other screens: at once). Only the first call that is ready counts.
 */
export function useSplashReady(ready: boolean): void {
  useEffect(() => {
    if (ready) current?.screenReady();
  }, [ready]);
}
