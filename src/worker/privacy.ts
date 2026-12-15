// `GET /api/privacy/contact`: where to write with privacy questions, for the landing page's privacy
// section. Public (no session), since the page is for signed-out visitors too. The address is the
// Worker's PRIVACY_CONTACT secret, set through Foreman like the others, so it is not in the code.
// Answers `{"email": null}` until it is set; the page then leaves the line out.

import { ApiError, json } from "./http.ts";

export const PRIVACY_CONTACT_PATH = "/api/privacy/contact";

/** A plausible email address, so a mistyped secret never shows as a broken mailto link. */
const EMAIL = /^[^\s@<>"]+@[^\s@<>"]+\.[^\s@<>"]+$/;

export function privacyContact(
  request: Request,
  contact: string | undefined,
): Response {
  if (request.method !== "GET" && request.method !== "HEAD") {
    throw new ApiError(405, "method_not_allowed", { headers: { allow: "GET, HEAD" } });
  }
  const email = contact?.trim();
  return json({ email: email && EMAIL.test(email) ? email : null });
}
