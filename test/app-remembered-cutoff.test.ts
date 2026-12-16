// Unit seam: the day cutoff remembered on the phone (src/app/remembered-cutoff.ts, ADR 0023), on a
// fake Storage.

import { describe, expect, it } from "vitest";
import {
  forgetCutoff,
  rememberCutoff,
  rememberedCutoff,
} from "../src/app/remembered-cutoff.ts";

function fakeStorage() {
  const items = new Map<string, string>();
  return {
    getItem: (k: string) => items.get(k) ?? null,
    setItem: (k: string, v: string) => void items.set(k, v),
    removeItem: (k: string) => void items.delete(k),
  };
}

describe("remembered cutoff", () => {
  it("is unknown until remembered, and gone once forgotten", () => {
    const store = fakeStorage();
    expect(rememberedCutoff(store)).toBeNull();
    rememberCutoff(300, store);
    expect(rememberedCutoff(store)).toBe(300);
    forgetCutoff(store);
    expect(rememberedCutoff(store)).toBeNull();
  });

  it("ignores a value that is not minutes of a day", () => {
    const store = fakeStorage();
    for (const bad of ["", "abc", "-1", "1440", "2.5"]) {
      store.setItem("ankr.dayCutoffMinutes", bad);
      expect(rememberedCutoff(store)).toBeNull();
    }
  });

  it("works without storage", () => {
    expect(rememberedCutoff(null)).toBeNull();
    expect(() => rememberCutoff(300, null)).not.toThrow();
  });
});
