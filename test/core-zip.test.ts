// Seam: unit, the pure zip pieces of src/core/zip.ts, read back by test/zip-reader.ts.
import { describe, expect, it } from "vitest";

import {
  centralDirectory,
  crc32,
  dataDescriptor,
  dosDateTime,
  localHeader,
  ZipTooLargeError,
  type ZipEntry,
} from "../src/core/zip.ts";
import { readZip } from "./zip-reader.ts";

const text = (s: string) => new TextEncoder().encode(s);

function build(files: { name: string; bytes: Uint8Array }[]): Uint8Array {
  const parts: Uint8Array[] = [];
  const entries: ZipEntry[] = [];
  let offset = 0;
  const { time, date } = dosDateTime(Date.parse("2026-12-15T06:30:00Z"));
  for (const { name, bytes } of files) {
    const start = offset;
    const crc = crc32(bytes);
    for (const part of [
      localHeader(name, time, date),
      bytes,
      dataDescriptor(crc, bytes.length),
    ]) {
      parts.push(part);
      offset += part.length;
    }
    entries.push({ name, crc, size: bytes.length, offset: start, time, date });
  }
  parts.push(centralDirectory(entries, offset));
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const p of parts) {
    out.set(p, at);
    at += p.length;
  }
  return out;
}

describe("crc32", () => {
  it("matches the standard check value, whole or in pieces", () => {
    expect(crc32(text("123456789"))).toBe(0xcbf43926);
    expect(crc32(text("6789"), crc32(text("12345")))).toBe(0xcbf43926);
    expect(crc32(new Uint8Array())).toBe(0);
  });
});

describe("dosDateTime", () => {
  it("packs a UTC time in two-second steps", () => {
    const { time, date } = dosDateTime(Date.parse("2026-12-15T06:30:45Z"));
    expect(time).toBe((6 << 11) | (30 << 5) | 22);
    expect(date).toBe(((2026 - 1980) << 9) | (12 << 5) | 15);
  });
});

describe("a zip built from the pieces", () => {
  it("reads back every file's name and bytes, including UTF-8 names and an empty file", () => {
    const files = [
      { name: "README.txt", bytes: text("hello") },
      {
        name: "photos/2026-12-14/café-1.jpg",
        bytes: new Uint8Array([0xff, 0xd8, 1, 2, 0xff, 0xd9]),
      },
      { name: "empty.txt", bytes: new Uint8Array() },
    ];
    const read = readZip(build(files));
    expect(read.map((f) => f.name)).toEqual(files.map((f) => f.name));
    read.forEach((f, i) => expect([...f.bytes]).toEqual([...files[i]!.bytes]));
  });

  it("refuses sizes past 4 GB, which need zip64", () => {
    expect(() => dataDescriptor(0, 2 ** 32)).toThrow(ZipTooLargeError);
  });
});
