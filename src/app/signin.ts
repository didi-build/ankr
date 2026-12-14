// The temporary sign-in page's logic (signin/index.html; ticket 6, ADR 0012). Ticket 8 replaces
// the page with the Rhythm Sign-in screen and can keep this flow:
//
//   not signed in        Sign in with fingerprint (passkey), or Sign in with Google
//   signed in, no passkey  Use fingerprint next time (registers a passkey on this phone)
//   signed in with one     signed in; Sign out
//
// The browser half of WebAuthn is @simplewebauthn/browser; the Worker's routes are in
// src/worker/auth-routes.ts.

import { startAuthentication, startRegistration } from "@simplewebauthn/browser";

/** What `?error=` from the Google callback means, in plain words. */
const ERRORS: Record<string, string> = {
  not_allowed: "That Google account isn't the one Ankr is set up for.",
  expired: "That took a little too long. Please try again.",
  google_cancelled: "Google sign-in was cancelled.",
  google_failed: "Google sign-in didn't go through. Please try again.",
};

const element = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const message = element<HTMLParagraphElement>("signin-message");
const passkeyButton = element<HTMLButtonElement>("signin-passkey");
const googleLink = element<HTMLAnchorElement>("signin-google");
const addPasskeyButton = element<HTMLButtonElement>("signin-add-passkey");
const signOutButton = element<HTMLButtonElement>("signin-sign-out");

interface SessionState {
  signedIn: boolean;
  hasPasskey: boolean;
}

async function post(path: string, body?: unknown): Promise<Response> {
  return fetch(path, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body ?? {}),
  });
}

function show(text: string, visible: HTMLElement[]): void {
  message.textContent = text;
  for (const button of [passkeyButton, googleLink, addPasskeyButton, signOutButton]) {
    button.hidden = !visible.includes(button);
  }
}

async function render(note?: string): Promise<void> {
  const answer = await fetch("/api/auth/session");
  if (!answer.ok) {
    show("Sign-in isn't set up yet.", []);
    return;
  }
  const state = (await answer.json()) as SessionState;
  if (!state.signedIn) {
    show(note ?? "Welcome back.", [passkeyButton, googleLink]);
  } else if (!state.hasPasskey) {
    show(note ?? "You're in. Add your fingerprint so next time is one touch.", [
      addPasskeyButton,
      signOutButton,
    ]);
  } else {
    show(note ?? "You're signed in.", [signOutButton]);
  }
}

passkeyButton.addEventListener("click", async () => {
  try {
    const optionsJSON = await (await post("/api/auth/passkey/login/options")).json();
    const response = await startAuthentication({ optionsJSON });
    const answer = await post("/api/auth/passkey/login/verify", response);
    await render(
      answer.ok ? "You're signed in." : "That didn't work. Try Google instead.",
    );
  } catch {
    await render("Fingerprint sign-in was cancelled.");
  }
});

addPasskeyButton.addEventListener("click", async () => {
  try {
    const optionsJSON = await (await post("/api/auth/passkey/register/options")).json();
    const response = await startRegistration({ optionsJSON });
    const answer = await post("/api/auth/passkey/register/verify", response);
    await render(answer.ok ? "Fingerprint added. Next time is one touch." : undefined);
  } catch {
    await render("Adding the fingerprint was cancelled.");
  }
});

signOutButton.addEventListener("click", async () => {
  await post("/api/auth/sign-out");
  await render("Signed out.");
});

const error = new URLSearchParams(location.search).get("error");
history.replaceState(null, "", location.pathname);
void render(error ? (ERRORS[error] ?? ERRORS.google_failed) : undefined);
