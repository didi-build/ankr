// Short-lived, signed cookies that carry a sign-in step's state between two requests (ADR 0018):
// Google's `state`, PKCE verifier and nonce from `/google/start` to `/google/callback`, and a
// WebAuthn challenge from `…/options` to `…/verify`. They need no table: the value is the state
// itself plus an HMAC under the `SESSION_SECRET` secret, so the phone can carry it but not forge or
// change it. The MAC covers the cookie's name, so one step's cookie can't stand in for another's.
//
// A flow cookie holds no personal data, only random values and, for passkey registration, the
// user id it was issued for.

import { readCookie, setCookie } from "./cookies.ts";
import { fromBase64Url, hmacSign, hmacVerify, toBase64Url } from "./crypto.ts";

const encoder = new TextEncoder();
const decoder = new TextDecoder();

/** A `Set-Cookie` value carrying `payload` for `ttlMs`, signed under `secret`. */
export async function sealFlow(
  secret: string,
  name: string,
  payload: Record<string, string>,
  now: number,
  ttlMs: number,
): Promise<string> {
  const body = toBase64Url(
    encoder.encode(JSON.stringify({ ...payload, exp: now + ttlMs })),
  );
  const signature = await hmacSign(secret, `${name}.${body}`);
  return setCookie(name, `${body}.${signature}`, Math.ceil(ttlMs / 1000));
}

/**
 * The payload of the flow cookie `name`, or null when it is missing, forged, changed or expired.
 * Every field is a string; `exp` is dropped.
 */
export async function openFlow(
  secret: string,
  request: Request,
  name: string,
  now: number,
): Promise<Record<string, string> | null> {
  const value = readCookie(request, name);
  if (!value) return null;
  const [body, signature, extra] = value.split(".");
  if (!body || !signature || extra !== undefined) return null;
  if (!(await hmacVerify(secret, `${name}.${body}`, signature))) return null;
  const bytes = fromBase64Url(body);
  if (!bytes) return null;
  const parsed: unknown = JSON.parse(decoder.decode(bytes));
  if (typeof parsed !== "object" || parsed === null) return null;
  const { exp, ...payload } = parsed as Record<string, unknown>;
  if (typeof exp !== "number" || exp <= now) return null;
  const fields: Record<string, string> = {};
  for (const [key, field] of Object.entries(payload)) {
    if (typeof field !== "string") return null;
    fields[key] = field;
  }
  return fields;
}
