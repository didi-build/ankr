// The slice of Cloudflare's D1 binding API that the D1 adapters use, typed here so the project
// needs no Workers type package. The real `env.DB` binding (and Wrangler's local one in tests) fits
// these shapes. Docs: https://developers.cloudflare.com/d1/worker-api/

export interface D1Result<T> {
  results: T[];
  meta: { changes: number };
}

export interface D1PreparedStatement {
  bind(...values: unknown[]): D1PreparedStatement;
  first<T>(): Promise<T | null>;
  all<T>(): Promise<D1Result<T>>;
  run(): Promise<D1Result<unknown>>;
}

export interface D1Database {
  prepare(query: string): D1PreparedStatement;
  batch(statements: D1PreparedStatement[]): Promise<D1Result<unknown>[]>;
}
