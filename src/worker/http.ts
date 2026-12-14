// JSON answers for the Worker's `/api` routes. Every answer is JSON and uncached (`no-store`):
// the phone keeps its own copy of the days it has seen (ADR 0010, rule 7), so the Worker never asks
// a browser or Cloudflare to cache user data.
//
// Error bodies carry a fixed code (`{"error":"invalid_request","field":"tz"}`) and never echo what
// the client sent, so no personal data ends up in an answer it was not meant for.

const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
};

/** A JSON answer with the Worker's standard headers. */
export function json(
  body: unknown,
  status = 200,
  extra: Record<string, string> = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...JSON_HEADERS, ...extra },
  });
}

/**
 * A request the Worker refuses, thrown by validation and handlers and turned into a JSON answer by
 * the router: `{"error": code}`, plus `field` when one input is at fault.
 */
export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly field: string | undefined;
  readonly headers: Record<string, string>;

  constructor(
    status: number,
    code: string,
    options: { field?: string; headers?: Record<string, string> } = {},
  ) {
    super(code);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.field = options.field;
    this.headers = options.headers ?? {};
  }

  toResponse(): Response {
    const body = this.field
      ? { error: this.code, field: this.field }
      : { error: this.code };
    return json(body, this.status, this.headers);
  }
}

/** 400 for one bad input, named by `field`. */
export const invalid = (field: string) =>
  new ApiError(400, "invalid_request", { field });
