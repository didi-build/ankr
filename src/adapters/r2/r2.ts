// The slice of Cloudflare's R2 binding API that the R2 adapter uses, typed here so the project
// needs no Workers type package (as src/adapters/d1/d1.ts does for D1). The real `env.BUCKET`
// binding, and Wrangler's local one in tests, fit these shapes.
// Docs: https://developers.cloudflare.com/r2/api/workers/workers-api-reference/

export interface R2HttpMetadata {
  contentType?: string;
}

export interface R2ObjectBody {
  body: ReadableStream<Uint8Array>;
  size: number;
  httpMetadata?: R2HttpMetadata;
}

export interface R2Objects {
  objects: { key: string }[];
  truncated: boolean;
}

export interface R2Bucket {
  put(
    key: string,
    value: Uint8Array,
    options?: { httpMetadata?: R2HttpMetadata },
  ): Promise<unknown>;
  get(key: string): Promise<R2ObjectBody | null>;
  /** `keys` may be one key or up to 1,000. */
  delete(keys: string | string[]): Promise<void>;
  list(options: { prefix: string; limit?: number }): Promise<R2Objects>;
}
