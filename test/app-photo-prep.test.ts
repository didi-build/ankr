// Seams: src/app/photo-prep.ts. `fitWithin` is unit-tested here with no browser. `preparePhoto`
// runs in a real headless browser (broader: Chromium's createImageBitmap, OffscreenCanvas and JPEG
// encoder), on a 4000 x 3000 JPEG carrying an EXIF segment with a location, and must come out
// 1600 px on the long side with no EXIF. Skipped when no Playwright browser is installed, as in
// CI's normal test job (like test/render-screenshots.test.ts); the Worker strips metadata again on
// upload either way (test/worker-api-photos.test.ts).
import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";

import { chromium } from "playwright-core";
import { build } from "vite";
import { describe, expect, it } from "vitest";

import { fitWithin, MAX_EDGE_PX } from "../src/app/photo-prep.ts";

describe("fitWithin (unit)", () => {
  it("shrinks the long side to the limit and keeps the shape", () => {
    expect(fitWithin(4032, 3024)).toEqual({ width: 1600, height: 1200 });
    expect(fitWithin(3024, 4032)).toEqual({ width: 1200, height: 1600 });
    expect(fitWithin(4000, 4000)).toEqual({ width: 1600, height: 1600 });
  });

  it("never enlarges a small photo, and never answers a side under 1 px", () => {
    expect(fitWithin(800, 600)).toEqual({ width: 800, height: 600 });
    expect(fitWithin(MAX_EDGE_PX, 10)).toEqual({ width: MAX_EDGE_PX, height: 10 });
    expect(fitWithin(100_000, 10)).toEqual({ width: 1600, height: 1 });
  });
});

const browserInstalled = (() => {
  try {
    return existsSync(chromium.executablePath());
  } catch {
    return false;
  }
})();

/** src/app/photo-prep.ts bundled for the page, exposing `preparePhoto` on `window`. */
async function bundlePhotoPrep(): Promise<string> {
  const entry = fileURLToPath(new URL("../src/app/photo-prep.ts", import.meta.url));
  const output = await build({
    configFile: false,
    logLevel: "silent",
    build: {
      write: false,
      minify: false,
      lib: { entry, formats: ["iife"], name: "photoPrep", fileName: "photo-prep" },
    },
  });
  const [result] = Array.isArray(output) ? output : [output];
  if (!result || !("output" in result)) throw new Error("no bundle");
  return result.output[0].code;
}

describe.skipIf(!browserInstalled)("preparePhoto (broader: headless Chromium)", () => {
  it("resizes a large photo to 1600 px and drops its EXIF location", async () => {
    const script = await bundlePhotoPrep();
    const browser = await chromium.launch();
    try {
      const page = await browser.newPage();
      await page.addScriptTag({ content: script });
      const result = await page.evaluate(async () => {
        // A 4000 x 3000 camera-like JPEG with an EXIF segment holding a location.
        const canvas = new OffscreenCanvas(4000, 3000);
        const context = canvas.getContext("2d")!;
        context.fillStyle = "#e8590c";
        context.fillRect(0, 0, 4000, 3000);
        const plain = new Uint8Array(
          await (await canvas.convertToBlob({ type: "image/jpeg" })).arrayBuffer(),
        );
        const text = "Exif\0\0MM\0*\0\0\0\x08\0\0GPS 43.6532N 79.3832W";
        const exif = [
          0xff,
          0xe1,
          0,
          text.length + 2,
          ...[...text].map((c) => c.charCodeAt(0)),
        ];
        const withExif = new Uint8Array([
          ...plain.slice(0, 2),
          ...exif,
          ...plain.slice(2),
        ]);
        const prep = (
          window as unknown as { photoPrep: typeof import("../src/app/photo-prep.ts") }
        ).photoPrep;
        const out = await prep.preparePhoto(
          new Blob([withExif], { type: "image/jpeg" }),
        );
        return {
          inHadGps: new TextDecoder("latin1").decode(withExif).includes("GPS 43"),
          outHasGps: new TextDecoder("latin1").decode(out.bytes).includes("GPS 43"),
          outHasExif: new TextDecoder("latin1").decode(out.bytes).includes("Exif"),
          width: out.width,
          height: out.height,
          size: out.bytes.length,
        };
      });
      expect(result).toMatchObject({
        inHadGps: true,
        outHasGps: false,
        outHasExif: false,
        width: 1600,
        height: 1200,
      });
      expect(result.size).toBeLessThan(600_000);
    } finally {
      await browser.close();
    }
  }, 60_000);
});
