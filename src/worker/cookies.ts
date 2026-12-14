// Reading and writing the Worker's cookies. Every cookie Ankr sets is `__Host-` prefixed (so it is
// bound to ankr.didi.build, with no Domain and Path `/`), HttpOnly (no script on the page can read
// it), Secure and SameSite=Lax (ADR 0012, rule 5). Lax still sends the cookie on Google's redirect
// back to the callback, which is a top-level navigation.

/** The value of the cookie `name` on the request, or null. */
export function readCookie(request: Request, name: string): string | null {
  const header = request.headers.get("cookie");
  if (!header) return null;
  for (const part of header.split(";")) {
    const index = part.indexOf("=");
    if (index === -1) continue;
    if (part.slice(0, index).trim() === name) return part.slice(index + 1).trim();
  }
  return null;
}

/** A `Set-Cookie` value for one of Ankr's cookies, kept for `maxAgeSeconds`. */
export function setCookie(name: string, value: string, maxAgeSeconds: number): string {
  return `${name}=${value}; Path=/; Max-Age=${maxAgeSeconds}; HttpOnly; Secure; SameSite=Lax`;
}

/** A `Set-Cookie` value that removes the cookie. */
export function clearCookie(name: string): string {
  return setCookie(name, "", 0);
}

/** The same answer with `Set-Cookie` headers added (each its own header, as cookies need). */
export function withCookies(response: Response, cookies: string[]): Response {
  if (cookies.length === 0) return response;
  const answer = new Response(response.body, response);
  for (const cookie of cookies) answer.headers.append("set-cookie", cookie);
  return answer;
}
