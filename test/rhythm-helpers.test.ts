// Unit seam: the Rhythm components' pure layout helpers and the Today pager's page builder.
// How the screens look is checked by CI's screen renders, not here.
import { describe, expect, it } from "vitest";
import { MIN_GAP, dotX, placeLogs } from "../components/day-strip/lanes.js";
import { trackLeft } from "../components/day-strip/track.js";
import { photoLook } from "../components/photo-stack/photo.js";
import { gapHeight } from "../components/timeline/Timeline.js";
import { DATE_LABEL, ROWS, pagerEntries } from "../screens/today/sample.js";

describe("gapHeight", () => {
  it("scales a gap with its minutes, never below 24px", () => {
    expect(gapHeight(150)).toBe(33);
    expect(gapHeight(240)).toBe(53);
    expect(gapHeight(10)).toBe(24);
  });
});

describe("trackLeft", () => {
  it("places 6 am at the start and 2 am the next day at the end, inside the card", () => {
    expect(trackLeft(6, 38)).toBe("calc(0.0% - 0px)");
    expect(trackLeft(16, 38)).toBe("calc(50.0% - 19px)");
    expect(trackLeft(26, 38)).toBe("calc(100.0% - 38px)");
    expect(trackLeft(30, 12)).toBe("calc(100.0% - 12px)");
  });
});

describe("photoLook", () => {
  it("draws the real photo when it has a URL, else a placeholder tone", () => {
    expect(photoLook({ url: "/api/photos/p1", tone: 2 })).toEqual({
      className: "r-ph",
      style: { backgroundImage: 'url("/api/photos/p1")' },
    });
    expect(photoLook({ url: null, tone: 3 })).toEqual({ className: "r-ph r-ph-3" });
    expect(photoLook({})).toEqual({ className: "r-ph r-ph-1" });
  });
});

describe("pagerEntries", () => {
  it("makes one page per entry, with the gap after the entry before it", () => {
    const pages = pagerEntries(ROWS.closed, DATE_LABEL);
    expect(pages.map((p) => p.name)).toEqual(["Lunch", "Afternoon snack", "Dinner"]);
    expect(pages.map((p) => p.gapLabel)).toEqual([
      undefined,
      "4h after lunch",
      "3h 10m after afternoon snack",
    ]);
  });
});

describe("placeLogs (Days strip lanes)", () => {
  const W = 326;

  it("keeps every dot at its true time, 6 am at the left and 2 am at the right", () => {
    expect(dotX(6, W)).toBe(5);
    expect(dotX(26, W)).toBe(W - 5);
    expect(dotX(16, W)).toBe(W / 2);
  });

  it("alternates logs above and below the line", () => {
    const lanes = placeLogs([9, 12, 15, 18, 21], W).map((p) => p.lane);
    expect(lanes).toEqual(["above", "below", "above", "below", "above"]);
  });

  it("leaves spread-out photos right over their dots", () => {
    for (const p of placeLogs([9, 13, 22, 23.2], W)) {
      expect(p.itemX).toBeCloseTo(p.dotX);
    }
  });

  it("slides close photos on the same side apart, leaving the dots where they are", () => {
    // 2:05, 2:50 and 3:30 pm after a 12:10 lunch: 12:10 and 2:50 share the top side.
    const hours = [12.17, 14.08, 14.83, 15.5];
    const places = placeLogs(hours, W);
    places.forEach((p, i) => expect(p.dotX).toBeCloseTo(dotX(hours[i]!, W)));
    for (const lane of ["above", "below"]) {
      const xs = places.filter((p) => p.lane === lane).map((p) => p.itemX);
      for (let i = 1; i < xs.length; i++)
        expect(xs[i]! - xs[i - 1]!).toBeGreaterThanOrEqual(MIN_GAP);
    }
    expect(places[2]!.itemX).toBeGreaterThan(places[2]!.dotX);
  });

  it("keeps photos inside the strip near 2 am, pulling earlier ones back", () => {
    const places = placeLogs([25, 25.5, 25.8, 26], W);
    for (const p of places) {
      expect(p.itemX).toBeGreaterThanOrEqual(19);
      expect(p.itemX).toBeLessThanOrEqual(W - 19);
    }
    expect(places[2]!.itemX - places[0]!.itemX).toBeGreaterThanOrEqual(MIN_GAP);
  });
});
