// Where a visitor goes when the API says they are signed out (ADR 0012, the landing page).
//
//   /            the landing page, in place: Ankr's front door for anyone not signed in
//   anything else (for example /add from the Log food shortcut)  sign-in, then the app

export type SignedOutView = "landing" | "signin";

/** What a signed-out visitor sees at `pathname`. */
export function signedOutView(pathname: string): SignedOutView {
  return pathname === "/" ? "landing" : "signin";
}
