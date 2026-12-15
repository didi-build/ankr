// A small zip reader for tests (stored files only), so the export can be checked byte for byte
// without a zip library. It reads the central directory, then each file's local header and bytes.
import { crc32 } from "../src/core/zip.ts";

export interface ReadFile {
  name: string;
  bytes: Uint8Array;
  crc: number;
}

export function readZip(zip: Uint8Array): ReadFile[] {
  const v = new DataView(zip.buffer, zip.byteOffset, zip.byteLength);
  const end = zip.length - 22;
  if (v.getUint32(end, true) !== 0x06054b50) throw new Error("no end record");
  const count = v.getUint16(end + 10, true);
  let at = v.getUint32(end + 16, true);
  const decoder = new TextDecoder();
  const files: ReadFile[] = [];
  for (let i = 0; i < count; i++) {
    if (v.getUint32(at, true) !== 0x02014b50) throw new Error("bad central entry");
    const crc = v.getUint32(at + 16, true);
    const size = v.getUint32(at + 24, true);
    const nameLength = v.getUint16(at + 28, true);
    const offset = v.getUint32(at + 42, true);
    const name = decoder.decode(zip.subarray(at + 46, at + 46 + nameLength));
    if (v.getUint32(offset, true) !== 0x04034b50) throw new Error("bad local header");
    const localName = v.getUint16(offset + 26, true);
    const dataAt = offset + 30 + localName;
    const bytes = zip.subarray(dataAt, dataAt + size);
    if (v.getUint32(dataAt + size, true) !== 0x08074b50)
      throw new Error("no descriptor");
    if (crc32(bytes) !== crc) throw new Error(`bad crc for ${name}`);
    files.push({ name, bytes, crc });
    at += 46 + nameLength;
  }
  return files;
}
