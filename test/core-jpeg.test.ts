// Seam: src/core/jpeg.ts (unit: pure byte logic on hand-built JPEGs, test/jpeg-fixture.ts). The
// phone and the Worker both run `cleanJpeg`, so these cases hold for both (ADR 0011, ADR 0016).
import { describe, expect, it } from "vitest";

import { cleanJpeg, NotAJpegError } from "../src/core/jpeg.ts";
import {
  containsText,
  fakeJpeg,
  headerMarkers,
  KEPT_MARKERS,
  SECRET,
} from "./jpeg-fixture.ts";

describe("cleanJpeg", () => {
  it("drops EXIF, XMP, IPTC and comments, and keeps what drawing the image needs", () => {
    const input = fakeJpeg(1600, 1200);
    expect(containsText(input, SECRET)).toBe(true);
    const { bytes } = cleanJpeg(input);
    expect(containsText(bytes, SECRET)).toBe(false);
    expect(headerMarkers(bytes)).toEqual(KEPT_MARKERS);
  });

  it("reads the width and height from the frame header", () => {
    expect(cleanJpeg(fakeJpeg(1600, 1200))).toMatchObject({
      width: 1600,
      height: 1200,
    });
    expect(cleanJpeg(fakeJpeg(900, 1600))).toMatchObject({ width: 900, height: 1600 });
  });

  it("copies the image data after start-of-scan unchanged", () => {
    const input = fakeJpeg();
    const { bytes } = cleanJpeg(input);
    expect([...bytes.slice(-7)]).toEqual([...input.slice(-7)]);
  });

  it("leaves a JPEG that has no metadata byte for byte the same", () => {
    const input = fakeJpeg(800, 600, false);
    expect([...cleanJpeg(input).bytes]).toEqual([...input]);
  });

  it("gives the same bytes when run twice (the phone, then the Worker)", () => {
    const once = cleanJpeg(fakeJpeg()).bytes;
    expect([...cleanJpeg(once).bytes]).toEqual([...once]);
  });

  it("refuses bytes that are not a JPEG, or are cut short", () => {
    const good = fakeJpeg();
    const png = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    for (const [name, bytes] of [
      ["empty", new Uint8Array()],
      ["png", png],
      ["cut in a header", good.slice(0, 30)],
      ["no image data", new Uint8Array([0xff, 0xd8, 0xff, 0xd9])],
      ["no frame header", new Uint8Array([0xff, 0xd8, 0xff, 0xda, 0, 2, 1, 2])],
    ] as const) {
      expect(() => cleanJpeg(bytes), name).toThrow(NotAJpegError);
    }
  });
});
