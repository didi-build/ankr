// Unit seam: the tap pill glide's edge timing (components/rhythm-base/pill-glide.ts), shared by the
// bottom nav and the Photos / Trends switch. The rAF wiring is checked by hand in a browser.
import { describe, expect, it } from "vitest";
import {
  GLIDE_LAG_MS,
  GLIDE_LEAD_MS,
  glideDone,
  glideEdges,
} from "../components/rhythm-base/pill-glide.ts";

const first = { left: 0, right: 74 };
const second = { left: 75, right: 149 };

describe("glideEdges", () => {
  it("starts where the pill was", () => {
    expect(glideEdges(first, second, 0)).toEqual(first);
  });

  it("lands exactly on the tapped slot", () => {
    expect(glideEdges(first, second, GLIDE_LEAD_MS + GLIDE_LAG_MS)).toEqual(second);
  });

  it("stretches on the way: the edge facing the target leads", () => {
    const mid = glideEdges(first, second, GLIDE_LAG_MS);
    expect(mid.left).toBe(0);
    expect(mid.right).toBeGreaterThan(first.right);
    expect(mid.right - mid.left).toBeGreaterThan(74);
  });

  it("leads with the left edge when moving left", () => {
    const mid = glideEdges(second, first, GLIDE_LAG_MS);
    expect(mid.right).toBe(second.right);
    expect(mid.left).toBeLessThan(second.left);
  });

  it("never gets narrower than the pill", () => {
    for (let t = 0; t <= GLIDE_LEAD_MS + GLIDE_LAG_MS; t += 10) {
      const e = glideEdges(first, second, t);
      expect(e.right - e.left).toBeGreaterThanOrEqual(74 - 1e-9);
    }
  });
});

describe("glideDone", () => {
  it("is done once both edges have landed", () => {
    expect(glideDone(GLIDE_LEAD_MS + GLIDE_LAG_MS - 1)).toBe(false);
    expect(glideDone(GLIDE_LEAD_MS + GLIDE_LAG_MS)).toBe(true);
  });
});
