// Unit seam: the splash's tide (src/app/splash.ts): where it heads at each loading step, how it
// follows that goal, and when the splash leaves. The page wiring (index.html's markup and CSS,
// requestAnimationFrame, the fonts) is behind `SplashHost`, faked here; the look is checked by hand
// in a phone-sized browser.
import { describe, expect, it } from "vitest";
import {
  ANCHOR_LANDS_MS,
  followTide,
  startSplash,
  tideGoal,
  type SplashHost,
  type TideSteps,
} from "../src/app/splash.ts";

const loading: TideSteps = { appRunning: true, fontsReady: false, screenReady: false };

describe("tideGoal", () => {
  it("heads for the top only once the screen and the fonts are both ready", () => {
    expect(tideGoal({ ...loading, fontsReady: true, screenReady: true }, 0)).toBe(1);
    expect(tideGoal({ ...loading, screenReady: true }, 60_000)).toBeLessThan(1);
    expect(tideGoal({ ...loading, fontsReady: true }, 60_000)).toBeLessThan(1);
  });

  it("starts higher with each step that has landed", () => {
    const running = tideGoal(loading, 0);
    const fonts = tideGoal({ ...loading, fontsReady: true }, 0);
    expect(fonts).toBeGreaterThan(running);
  });

  it("keeps creeping while it waits, but never reaches the top", () => {
    const a = tideGoal(loading, 500);
    const b = tideGoal(loading, 2000);
    const c = tideGoal(loading, 600_000);
    expect(b).toBeGreaterThan(a);
    expect(c).toBeGreaterThan(b);
    expect(c).toBeLessThan(0.9);
  });
});

describe("followTide", () => {
  /** The tide's levels over `seconds` at 60 frames a second toward `goal`. */
  function run(goal: number, seconds: number, smooth = 0.3) {
    let tide = { level: 0, speed: 0 };
    const levels: number[] = [];
    for (let i = 0; i < seconds * 60; i++) {
      tide = followTide(tide, goal, smooth, 1 / 60);
      levels.push(tide.level);
    }
    return levels;
  }

  it("never jumps: the first frame barely moves, then it speeds up", () => {
    const levels = run(1, 1);
    expect(levels[0]).toBeLessThan(0.05);
    expect(levels[5]! - levels[4]!).toBeGreaterThan(levels[1]! - levels[0]!);
  });

  it("arrives without overshooting and never goes back down", () => {
    const levels = run(1, 3);
    expect(levels.at(-1)).toBeGreaterThan(0.998);
    expect(Math.max(...levels)).toBeLessThanOrEqual(1);
    for (let i = 1; i < levels.length; i++) {
      expect(levels[i]).toBeGreaterThanOrEqual(levels[i - 1]!);
    }
  });

  it("holds its level when the goal is below it", () => {
    expect(followTide({ level: 0.5, speed: 0 }, 0.2, 0.3, 1 / 60).level).toBe(0.5);
  });
});

/** A page with a fake clock and frames; `step` runs one frame 16 ms later. */
function fakePage(options: { cssTide?: number; reducedMotion?: boolean } = {}) {
  let now = 300;
  let queued: (() => void) | null = null;
  let resolveFonts: () => void = () => {};
  const seen: { tides: number[]; finished: null | { fade: boolean } } = {
    tides: [],
    finished: null,
  };
  const host: SplashHost = {
    now: () => now,
    frame: (callback) => {
      queued = callback;
    },
    cssTide: () => options.cssTide ?? 0,
    setTide: (level) => seen.tides.push(level),
    reducedMotion: () => options.reducedMotion === true,
    fontsReady: new Promise<void>((resolve) => (resolveFonts = resolve)),
    finish: (fade) => (seen.finished = { fade }),
  };
  const page = {
    get tides() {
      return seen.tides;
    },
    get finished() {
      return seen.finished;
    },
    host,
    step(frames = 1) {
      for (let i = 0; i < frames && queued; i++) {
        const callback = queued;
        queued = null;
        now += 16;
        callback();
      }
    },
    async fontsLoad() {
      resolveFonts();
      await Promise.resolve();
      await Promise.resolve();
    },
  };
  return page;
}

describe("startSplash", () => {
  it("holds the tide until the anchor has landed", () => {
    const page = fakePage();
    startSplash(page.host);
    page.step(Math.floor((ANCHOR_LANDS_MS - 320) / 16));
    expect(page.tides).toEqual([]);
    page.step(5);
    expect(page.tides.length).toBeGreaterThan(0);
  });

  it("carries on from where the page's CSS left the tide", () => {
    const page = fakePage({ cssTide: 0.15 });
    startSplash(page.host);
    page.step(40);
    expect(page.tides[0]).toBeGreaterThanOrEqual(0.15);
  });

  it("rises smoothly while loading and leaves only once the screen and fonts are ready", async () => {
    const page = fakePage();
    const splash = startSplash(page.host);
    page.step(120);
    expect(page.finished).toBeNull();
    splash.screenReady();
    page.step(120);
    expect(page.finished).toBeNull();
    await page.fontsLoad();
    page.step(120);
    expect(page.tides.at(-1)).toBe(1);
    expect(page.finished).toEqual({ fade: false });
    for (let i = 1; i < page.tides.length; i++) {
      expect(page.tides[i]! - page.tides[i - 1]!).toBeGreaterThanOrEqual(0);
      expect(page.tides[i]! - page.tides[i - 1]!).toBeLessThan(0.12);
    }
  });

  it("gives up waiting when told to, so the screen always shows", () => {
    const page = fakePage();
    const splash = startSplash(page.host);
    splash.giveUp();
    page.step(120);
    expect(page.finished).toEqual({ fade: false });
  });

  it("fades out instead of raising the tide under reduced motion", async () => {
    const page = fakePage({ reducedMotion: true });
    const splash = startSplash(page.host);
    splash.screenReady();
    await page.fontsLoad();
    page.step(2);
    expect(page.finished).toEqual({ fade: true });
  });
});
