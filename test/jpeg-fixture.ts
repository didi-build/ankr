// Small hand-built JPEGs for tests. Only the header segments are real: `cleanJpeg` and the Worker
// read headers and copy the image data unchanged, so the data after start-of-scan is filler.

const segment = (marker: number, payload: number[]): number[] => {
  const length = payload.length + 2;
  return [0xff, marker, length >> 8, length & 0xff, ...payload];
};
const ascii = (text: string) => [...text].map((char) => char.charCodeAt(0));

/** Text hidden in the metadata segments, to check it is gone after cleaning. */
export const SECRET = "GPS 43.6532N 79.3832W";

/** The segments a cleaned fixture keeps, in order, by marker. */
export const KEPT_MARKERS = [0xe0, 0xe2, 0xdb, 0xc0, 0xc4, 0xda];

/**
 * A JPEG `width` x `height` with, unless `metadata` is false, an EXIF segment, an XMP segment, an
 * IPTC segment and a comment, each holding `SECRET`.
 */
export function fakeJpeg(
  width = 1600,
  height = 1200,
  metadata = true,
): Uint8Array<ArrayBuffer> {
  const exif = segment(0xe1, [
    ...ascii("Exif\0\0MM\0*\0\0\0\x08\0\0"),
    ...ascii(SECRET),
  ]);
  const xmp = segment(0xe1, [
    ...ascii("http://ns.adobe.com/xap/1.0/\0"),
    ...ascii(SECRET),
  ]);
  const iptc = segment(0xed, [...ascii("Photoshop 3.0\0"), ...ascii(SECRET)]);
  const comment = segment(0xfe, ascii(SECRET));
  const bytes = [
    0xff,
    0xd8,
    ...segment(0xe0, ascii("JFIF\0\x01\x01\0\0\x01\0\x01\0\0")),
    ...(metadata ? exif : []),
    ...segment(0xe2, ascii("ICC_PROFILE\0\x01\x01fake")),
    ...(metadata ? xmp : []),
    ...segment(0xdb, [0, ...new Array<number>(64).fill(1)]),
    ...(metadata ? iptc : []),
    ...segment(0xc0, [
      8,
      height >> 8,
      height & 0xff,
      width >> 8,
      width & 0xff,
      1,
      1,
      0x11,
      0,
    ]),
    ...(metadata ? comment : []),
    ...segment(0xc4, [0, ...new Array<number>(16).fill(0)]),
    ...segment(0xda, [1, 1, 0, 0, 0x3f, 0]),
    0x12,
    0x34,
    0xff,
    0x00,
    0x56,
    0xff,
    0xd9,
  ];
  return new Uint8Array(bytes);
}

/** The markers of a JPEG's header segments, in order, up to and including start-of-scan. */
export function headerMarkers(jpeg: Uint8Array): number[] {
  const markers: number[] = [];
  let offset = 2;
  while (offset < jpeg.length) {
    const marker = jpeg[offset + 1]!;
    markers.push(marker);
    if (marker === 0xda) break;
    offset += 2 + ((jpeg[offset + 2]! << 8) | jpeg[offset + 3]!);
  }
  return markers;
}

/** True when `bytes` contains `text` as ASCII. */
export function containsText(bytes: Uint8Array, text: string): boolean {
  return Buffer.from(bytes).includes(Buffer.from(text, "latin1"));
}
