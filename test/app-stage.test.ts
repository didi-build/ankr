// Unit seam: which pages the shell keeps mounted and in what role (src/app/stage.ts, ADR 0023).

import { describe, expect, it } from "vitest";
import { stageSlots } from "../src/app/stage.ts";

describe("stageSlots", () => {
  it("draws only the current page at first", () => {
    expect(
      stageSlots({ current: "/", leaving: null, peek: null, kept: new Set(["/"]) }),
    ).toEqual([{ path: "/", role: "current" }]);
  });

  it("keeps Today and Days mounted, the one out of view parked", () => {
    expect(
      stageSlots({
        current: "/days",
        leaving: null,
        peek: null,
        kept: new Set(["/", "/days"]),
      }),
    ).toEqual([
      { path: "/", role: "parked" },
      { path: "/days", role: "current" },
    ]);
  });

  it("never keeps Add or Settings once they are out of view", () => {
    expect(
      stageSlots({
        current: "/",
        leaving: null,
        peek: null,
        kept: new Set(["/", "/add", "/settings"]),
      }),
    ).toEqual([{ path: "/", role: "current" }]);
  });

  it("shows the leaving page during its exit, and the swipe's incoming page as peek", () => {
    expect(
      stageSlots({
        current: "/settings",
        leaving: "/",
        peek: null,
        kept: new Set(["/", "/days"]),
      }),
    ).toEqual([
      { path: "/", role: "leaving" },
      { path: "/days", role: "parked" },
      { path: "/settings", role: "current" },
    ]);
    expect(
      stageSlots({
        current: "/",
        leaving: null,
        peek: "/days",
        kept: new Set(["/", "/days"]),
      }),
    ).toEqual([
      { path: "/", role: "current" },
      { path: "/days", role: "peek" },
    ]);
  });

  it("keeps the same order whatever the roles, so no page's DOM is moved", () => {
    const kept = new Set(["/", "/days"]);
    const orders = [
      stageSlots({ current: "/", leaving: null, peek: "/days", kept }),
      stageSlots({ current: "/days", leaving: null, peek: "/", kept }),
      stageSlots({ current: "/add", leaving: "/days", peek: null, kept }),
      stageSlots({ current: "/days", leaving: "/add", peek: null, kept }),
    ].map((slots) =>
      slots.map((s) => s.path).filter((p) => p === "/" || p === "/days"),
    );
    for (const order of orders) expect(order).toEqual(["/", "/days"]);
  });
});
