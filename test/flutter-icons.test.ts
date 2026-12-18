// Unit seam: app/lib/theme/rhythm_icons.g.dart, the Flutter app's icons (ADR 0029), is still what
// scripts/flutter-icons.ts makes from components/rhythm-base/icons.tsx. If this fails after an icon
// change, run `node scripts/flutter-icons.ts` and commit the Dart file.

import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import {
  FLUTTER_ICONS_PATH,
  flutterIconsDart,
  readIcons,
} from "../scripts/flutter-icons.ts";

describe("Flutter icons", () => {
  it("finds every icon in icons.tsx", () => {
    const source = readFileSync("components/rhythm-base/icons.tsx", "utf8");
    const exported = [...source.matchAll(/export function (\w+)Icon\(/g)].map(
      (m) => m[1],
    );
    expect(readIcons().map((icon) => icon.name)).toEqual(exported);
  });

  it("are up to date with icons.tsx", () => {
    expect(readFileSync(FLUTTER_ICONS_PATH, "utf8")).toBe(flutterIconsDart());
  });
});
