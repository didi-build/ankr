// Seam: the Account sheet's drag-to-close rule, screens/settings/sheet-drag.ts `closesOnRelease`
// (unit, pure). The touch wiring itself is checked by hand on the phone.
import { describe, expect, it } from "vitest";

import {
  CLOSE_DRAG_PX,
  CLOSE_FLICK_PX_PER_MS,
  closesOnRelease,
} from "../screens/settings/sheet-drag.ts";

describe("closesOnRelease", () => {
  it("closes after a long drag, even let go slowly", () => {
    expect(closesOnRelease(CLOSE_DRAG_PX + 1, 0)).toBe(true);
  });

  it("closes after a short downward flick", () => {
    expect(closesOnRelease(30, CLOSE_FLICK_PX_PER_MS + 0.1)).toBe(true);
  });

  it("springs back after a short slow drag, or one that ends moving up", () => {
    expect(closesOnRelease(CLOSE_DRAG_PX - 1, 0.1)).toBe(false);
    expect(closesOnRelease(80, -1)).toBe(false);
  });

  it("never closes without a downward drag", () => {
    expect(closesOnRelease(0, 5)).toBe(false);
  });
});
