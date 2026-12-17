// Unit seam: the rubber-band resistance curve (src/app/rubber-band.ts). The touch wiring is
// checked by hand in a phone-sized browser; this pins the feel of the stretch.
import { describe, expect, it } from "vitest";
import { REFRESH_AT_PX, refreshProgress, rubberBand } from "../src/app/rubber-band.ts";

describe("rubberBand", () => {
  it("does not move at the edge itself", () => {
    expect(rubberBand(0, 600)).toBe(0);
  });

  it("starts at about half the finger's travel", () => {
    const moved = rubberBand(10, 600);
    expect(moved).toBeGreaterThan(5);
    expect(moved).toBeLessThan(5.6);
  });

  it("resists more the further it is pulled, and never reaches the list's height", () => {
    const a = rubberBand(100, 600);
    const b = rubberBand(200, 600);
    expect(b - a).toBeLessThan(a);
    expect(rubberBand(100_000, 600)).toBeLessThan(600);
  });

  it("keeps the direction of the pull", () => {
    expect(rubberBand(-120, 600)).toBeCloseTo(-rubberBand(120, 600));
  });

  it("does nothing on a list with no height", () => {
    expect(rubberBand(50, 0)).toBe(0);
  });
});

describe("refreshProgress", () => {
  it("grows with the pull and arms at REFRESH_AT_PX", () => {
    expect(refreshProgress(0)).toBe(0);
    expect(refreshProgress(REFRESH_AT_PX / 2)).toBeCloseTo(0.5);
    expect(refreshProgress(REFRESH_AT_PX)).toBe(1);
    expect(refreshProgress(REFRESH_AT_PX * 3)).toBe(1);
  });

  it("never arms on a bottom pull (negative offset)", () => {
    expect(refreshProgress(-200)).toBe(0);
  });

  it("is reachable with a comfortable pull on a phone-sized list", () => {
    // About 170px of finger travel on a 600px list.
    expect(refreshProgress(rubberBand(170, 600))).toBe(1);
  });
});
