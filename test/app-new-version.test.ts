// Unit seam: spotting a newer deploy from two app pages (src/app/new-version.ts). The fetch around
// it is a single call, checked by hand.
import { describe, expect, it } from "vitest";
import { isNewerDeploy } from "../src/app/new-version.ts";

const page = (...files: string[]) =>
  `<html><head>${files.map((f) => `<script type="module" src="${f}"></script>`).join("")}</head></html>`;

describe("isNewerDeploy", () => {
  it("is false when the deployed page loads the same files", () => {
    expect(
      isNewerDeploy(
        page("/assets/main-a1.js", "/assets/main-b2.css"),
        page("/assets/main-a1.js", "/assets/main-b2.css"),
      ),
    ).toBe(false);
  });

  it("is true when a hashed file changed", () => {
    expect(isNewerDeploy(page("/assets/main-a1.js"), page("/assets/main-c3.js"))).toBe(
      true,
    );
  });

  it("is true when the deployed page loads an extra file", () => {
    expect(
      isNewerDeploy(
        page("/assets/main-a1.js"),
        page("/assets/main-a1.js", "/assets/x-d4.css"),
      ),
    ).toBe(true);
  });

  it("never counts a page without hashed files (dev server, prototype) as out of date", () => {
    expect(isNewerDeploy("<html></html>", page("/assets/main-a1.js"))).toBe(false);
  });

  it("ignores an answer that is not an app page", () => {
    expect(isNewerDeploy(page("/assets/main-a1.js"), "<html>Offline</html>")).toBe(
      false,
    );
  });
});
