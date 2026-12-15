// Reading and cleaning a JPEG photo before it is stored (ADR 0009, ADR 0016). Pure byte logic, so
// the phone and the Worker share it (ADR 0011's rule for src/core): the phone runs it after its
// resize, and the Worker runs it again on every upload, so a photo is clean even if a phone skips
// the step.
//
// `cleanJpeg` walks the JPEG's header segments up to the image data and:
// - drops the metadata segments: APP1 (EXIF, with GPS location, and XMP), APP3 to APP13 (APP13 is
//   IPTC), APP15 and comments;
// - keeps what drawing the image needs: tables, frame header, APP0 (JFIF), APP2 (ICC colour
//   profile) and APP14 (Adobe colour transform);
// - reads the width and height from the frame header, so the Worker never takes them from the
//   client (overview, "Principles").
// The image data after the start-of-scan marker is copied unchanged.

/** A cleaned JPEG and the size it draws at. */
export interface CleanJpeg {
  bytes: Uint8Array;
  width: number;
  height: number;
}

/** The bytes are not a JPEG this app can store (not baseline/progressive, or cut short). */
export class NotAJpegError extends Error {
  constructor(reason: string) {
    super(`not a usable JPEG: ${reason}`);
    this.name = "NotAJpegError";
  }
}

const SOI = 0xd8;
const EOI = 0xd9;
const SOS = 0xda;
/** APP segments kept: APP0 JFIF, APP2 ICC profile, APP14 Adobe. */
const KEPT_APP = new Set([0xe0, 0xe2, 0xee]);
const COM = 0xfe;

/** True for a start-of-frame marker (SOF0 to SOF15), which holds the image size. */
function isStartOfFrame(marker: number): boolean {
  return marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker);
}

function isDroppedMetadata(marker: number): boolean {
  return marker === COM || (marker >= 0xe0 && marker <= 0xef && !KEPT_APP.has(marker));
}

/** The JPEG without its metadata segments, with its size. Throws `NotAJpegError`. */
export function cleanJpeg(input: Uint8Array): CleanJpeg {
  if (input.length < 4 || input[0] !== 0xff || input[1] !== SOI) {
    throw new NotAJpegError("no start-of-image marker");
  }
  const kept: Uint8Array[] = [input.subarray(0, 2)];
  let width = 0;
  let height = 0;
  let offset = 2;
  while (offset < input.length) {
    if (input[offset] !== 0xff) throw new NotAJpegError("bad segment marker");
    // Any number of 0xFF fill bytes may come before a marker.
    let markerAt = offset + 1;
    while (input[markerAt] === 0xff) markerAt += 1;
    const marker = input[markerAt];
    if (marker === undefined) break;
    if (marker === EOI) throw new NotAJpegError("no image data");
    if (markerAt + 2 >= input.length) throw new NotAJpegError("cut short");
    const length = (input[markerAt + 1]! << 8) | input[markerAt + 2]!;
    const end = markerAt + 1 + length;
    if (length < 2 || end > input.length) throw new NotAJpegError("cut short");

    if (marker === SOS) {
      if (width === 0 || height === 0) throw new NotAJpegError("no frame header");
      kept.push(input.subarray(offset));
      return { bytes: concat(kept), width, height };
    }
    if (isStartOfFrame(marker)) {
      if (length < 7) throw new NotAJpegError("short frame header");
      height = (input[markerAt + 4]! << 8) | input[markerAt + 5]!;
      width = (input[markerAt + 6]! << 8) | input[markerAt + 7]!;
    }
    if (!isDroppedMetadata(marker)) kept.push(input.subarray(markerAt - 1, end));
    offset = end;
  }
  throw new NotAJpegError("no image data");
}

function concat(parts: Uint8Array[]): Uint8Array {
  const out = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0));
  let at = 0;
  for (const part of parts) {
    out.set(part, at);
    at += part.length;
  }
  return out;
}
