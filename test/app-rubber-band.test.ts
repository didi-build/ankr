// Unit seam: the rubber-band resistance curve (src/app/rubber-band.ts). The touch wiring is
// checked by hand in a phone-sized browser; this pins the feel of the stretch.
import { describe, expect, it } from "vitest";
import { rubberBand } from "../src/app/rubber-band.ts";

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
