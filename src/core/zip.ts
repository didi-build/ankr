// The pieces of a zip archive, for Export (ADR 0020). Pure: bytes in, bytes out, no streams, so the
// Worker (src/worker/export.ts) can stream an archive of any size while this stays testable.
//
// Files are stored, not compressed (method 0), since JPEGs don't shrink. Each file's checksum and
// size follow its bytes in a "data descriptor" (flag bit 3), so a file can be sent before its
// checksum is known. Names are UTF-8 (flag bit 11). No zip64: an archive must stay under 4 GB.
// Format: PKWARE APPNOTE.TXT, sections 4.3.7 to 4.3.16.

const FLAGS = 0x0808; // bit 3: sizes in a data descriptor; bit 11: UTF-8 names
const VERSION = 20; // 2.0, enough for stored files and data descriptors
const LIMIT = 0xffffffff;

/** One file as the central directory lists it, once its bytes have been written. */
export interface ZipEntry {
  name: string;
  crc: number;
  size: number;
  /** Where the file's local header starts in the archive. */
  offset: number;
  /** DOS time and date (see `dosDateTime`). */
  time: number;
  date: number;
}

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

/** CRC-32 of `bytes`, continuing from `crc` (the result for the bytes before; 0 to start). */
export function crc32(bytes: Uint8Array, crc = 0): number {
  let c = ~crc >>> 0;
  for (const byte of bytes) c = CRC_TABLE[(c ^ byte) & 0xff]! ^ (c >>> 8);
  return ~c >>> 0;
}

/** A UTC time in ms as the DOS time and date a zip stores (2-second steps, years 1980 to 2107). */
export function dosDateTime(ms: number): { time: number; date: number } {
  const d = new Date(ms);
  const year = Math.min(Math.max(d.getUTCFullYear(), 1980), 2107);
  return {
    time: (d.getUTCHours() << 11) | (d.getUTCMinutes() << 5) | (d.getUTCSeconds() >> 1),
    date: ((year - 1980) << 9) | ((d.getUTCMonth() + 1) << 5) | d.getUTCDate(),
  };
}

/** The local header that goes before a file's bytes. */
export function localHeader(name: string, time: number, date: number): Uint8Array {
  const nameBytes = new TextEncoder().encode(name);
  const out = new Uint8Array(30 + nameBytes.length);
  const v = new DataView(out.buffer);
  v.setUint32(0, 0x04034b50, true);
  v.setUint16(4, VERSION, true);
  v.setUint16(6, FLAGS, true);
  v.setUint16(8, 0, true); // stored
  v.setUint16(10, time, true);
  v.setUint16(12, date, true);
  // CRC and sizes (14 to 25) stay 0: they follow in the data descriptor.
  v.setUint16(26, nameBytes.length, true);
  out.set(nameBytes, 30);
  return out;
}

/** The data descriptor that goes after a file's bytes. */
export function dataDescriptor(crc: number, size: number): Uint8Array {
  checkLimit(size);
  const out = new Uint8Array(16);
  const v = new DataView(out.buffer);
  v.setUint32(0, 0x08074b50, true);
  v.setUint32(4, crc, true);
  v.setUint32(8, size, true); // compressed size: the same, as nothing is compressed
  v.setUint32(12, size, true);
  return out;
}

/** The central directory and its end record, which close the archive. `offset` is where it starts. */
export function centralDirectory(entries: ZipEntry[], offset: number): Uint8Array {
  const encoder = new TextEncoder();
  const names = entries.map((e) => encoder.encode(e.name));
  if (entries.length > 0xffff) throw new ZipTooLargeError();
  const size = names.reduce((sum, n) => sum + 46 + n.length, 0);
  checkLimit(offset + size);
  const out = new Uint8Array(size + 22);
  const v = new DataView(out.buffer);
  let at = 0;
  entries.forEach((entry, i) => {
    const name = names[i]!;
    checkLimit(entry.offset);
    v.setUint32(at, 0x02014b50, true);
    v.setUint16(at + 4, VERSION, true);
    v.setUint16(at + 6, VERSION, true);
    v.setUint16(at + 8, FLAGS, true);
    v.setUint16(at + 10, 0, true);
    v.setUint16(at + 12, entry.time, true);
    v.setUint16(at + 14, entry.date, true);
    v.setUint32(at + 16, entry.crc, true);
    v.setUint32(at + 20, entry.size, true);
    v.setUint32(at + 24, entry.size, true);
    v.setUint16(at + 28, name.length, true);
    // Extra field, comment, disk number, attributes: all 0 (30 to 41).
    v.setUint32(at + 42, entry.offset, true);
    out.set(name, at + 46);
    at += 46 + name.length;
  });
  v.setUint32(at, 0x06054b50, true);
  v.setUint16(at + 8, entries.length, true);
  v.setUint16(at + 10, entries.length, true);
  v.setUint32(at + 12, size, true);
  v.setUint32(at + 16, offset, true);
  return out;
}

/** Thrown when an archive would pass 4 GB or 65,535 files, which needs zip64. */
export class ZipTooLargeError extends Error {
  constructor() {
    super("zip archive would pass 4 GB");
    this.name = "ZipTooLargeError";
  }
}

function checkLimit(n: number): void {
  if (n > LIMIT) throw new ZipTooLargeError();
}
