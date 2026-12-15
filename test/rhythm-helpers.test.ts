// Unit seam: the Rhythm components' pure layout helpers and the Today pager's page builder.
// How the screens look is checked by CI's screen renders, not here.
import { describe, expect, it } from "vitest";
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
