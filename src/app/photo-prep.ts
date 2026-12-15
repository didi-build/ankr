// Getting a photo ready on the phone before it is queued or sent (ADR 0009, rule 6; ADR 0016):
// shrink it to `MAX_EDGE_PX` on the long side, turn it upright, re-encode it as JPEG and strip its
// metadata. Re-drawing on a canvas already drops EXIF (location included); `cleanJpeg` then checks
// the result and drops any metadata segment a browser might still write. The Worker runs
// `cleanJpeg` again on upload, so a photo is clean even if this step is skipped.
//
// Browser only (createImageBitmap, OffscreenCanvas). `fitWithin` is pure and unit-tested; the
// whole step runs in a real browser in test/app-photo-prep.test.ts.

import { cleanJpeg } from "../core/jpeg.ts";

/** The long side of a stored photo, in pixels: about 300 KB as JPEG. */
export const MAX_EDGE_PX = 1600;

/** JPEG quality for stored photos, 0 to 1. */
export const JPEG_QUALITY = 0.82;

/** A photo ready to queue: JPEG bytes without metadata, and the size it draws at. */
export interface PreparedPhoto {
  bytes: Uint8Array;
  width: number;
  height: number;
}

/**
 * The size to draw a `width` x `height` image at so its long side is at most `maxEdge`, keeping its
 * shape. A smaller image keeps its size (never enlarged). Sides are whole pixels, at least 1.
 */
export function fitWithin(
  width: number,
  height: number,
  maxEdge = MAX_EDGE_PX,
): { width: number; height: number } {
  const scale = Math.min(1, maxEdge / Math.max(width, height));
  return {
    width: Math.max(1, Math.round(width * scale)),
    height: Math.max(1, Math.round(height * scale)),
  };
}

/** Resizes, turns upright and strips a photo the camera or library gave (any image type). */
export async function preparePhoto(file: Blob): Promise<PreparedPhoto> {
  // "from-image" applies the EXIF orientation before the EXIF is dropped.
  const bitmap = await createImageBitmap(file, { imageOrientation: "from-image" });
  try {
    const size = fitWithin(bitmap.width, bitmap.height);
    const canvas = new OffscreenCanvas(size.width, size.height);
    const context = canvas.getContext("2d");
    if (!context) throw new Error("no 2D canvas");
    context.drawImage(bitmap, 0, 0, size.width, size.height);
    const blob = await canvas.convertToBlob({
      type: "image/jpeg",
      quality: JPEG_QUALITY,
    });
    return cleanJpeg(new Uint8Array(await blob.arrayBuffer()));
  } finally {
    bitmap.close();
  }
}
