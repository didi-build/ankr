// Unit seam: test/fixtures/core-cases.json, the day and gap rule cases the Flutter app's Dart port
// is checked against (ADR 0029), still matches what src/core answers. If this fails after a rule
// change, run `node scripts/core-cases.ts` and commit the file, so the Dart port is checked against
// the new answers too.

import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { CORE_CASES_PATH, coreCasesJson } from "../scripts/core-cases.ts";

describe("shared core cases", () => {
  it("are up to date with src/core", () => {
    expect(readFileSync(CORE_CASES_PATH, "utf8")).toBe(coreCasesJson());
  });
});
