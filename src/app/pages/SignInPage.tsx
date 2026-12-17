// Sign-in wired to the Worker (ADR 0012, src/worker/auth-routes.ts), replacing the temporary
// /signin/ page. The Google routes send the phone back here, with `?error=` when refused.
//
//   signed in with a passkey            → Today
//   signed in, no passkey (just Google) → offer a passkey; "Not now" goes to Today
//   signed out, passkey on this phone   → "Welcome back", which asks for the passkey at once
//   signed out otherwise                → Continue with Google
//
// Whether this phone has a passkey is remembered in localStorage; it says nothing about the person.

import { startAuthentication, startRegistration } from "@simplewebauthn/browser";
import { useEffect, useRef, useState } from "react";
import { useNavigate } from "react-router-dom";
import { SignInScreen, type SignInStep } from "../../../screens/signin/SignInScreen.js";
import { GOOGLE_START } from "../api.ts";
import { useApp } from "../context.tsx";
import { useSplashReady } from "../splash.ts";

/** Set once a passkey was made or used on this phone. */
export const HAS_PASSKEY_KEY = "ankr.hasPasskey";

/** What `?error=` from the Google callback means, in plain words. */
const ERRORS: Record<string, string> = {
  not_allowed: "That Google account isn’t the one Ankr is set up for.",
  expired: "That took a little too long. Please try again.",
  google_cancelled: "Google sign-in was cancelled.",
  google_failed: "Google sign-in didn’t go through. Please try again.",
};

const rememberPasskey = () => localStorage.setItem(HAS_PASSKEY_KEY, "1");

export function SignInPage() {
  useSplashReady(true);
  const { api } = useApp();
  const navigate = useNavigate();
  const [step, setStep] = useState<SignInStep | null>(null);
  const [notice, setNotice] = useState<string>();
  const started = useRef(false);

  const passkeyLogin = async () => {
    try {
      const optionsJSON =
        await api.passkeyOptions<
          Parameters<typeof startAuthentication>[0]["optionsJSON"]
        >("login");
      const response = await startAuthentication({ optionsJSON });
      if (await api.passkeyVerify("login", response)) {
        rememberPasskey();
        navigate("/", { replace: true });
        return;
      }
      setNotice("That didn’t work. Try Google instead.");
    } catch {
      setNotice("Passkey sign-in was cancelled.");
    }
  };

  useEffect(() => {
    if (started.current) return;
    started.current = true;
    const error = new URLSearchParams(location.search).get("error");
    if (error) {
      setNotice(ERRORS[error] ?? ERRORS.google_failed);
      history.replaceState(null, "", location.pathname);
    }
    api.session().then(
      (session) => {
        if (session.signedIn && session.hasPasskey) {
          rememberPasskey();
          navigate("/", { replace: true });
        } else if (session.signedIn) {
          setStep("passkey");
        } else if (!error && localStorage.getItem(HAS_PASSKEY_KEY)) {
          setStep("returning");
          void passkeyLogin();
        } else {
          setStep("first");
        }
      },
      () => {
        setNotice("Sign-in isn’t reachable right now. Please try again soon.");
        setStep("first");
      },
    );
    // Runs once per visit.
  }, []);

  if (step === null) return <div className="r-screen" />;
  return (
    <SignInScreen
      step={step}
      notice={notice}
      onGoogle={() => window.location.assign(GOOGLE_START)}
      onSavePasskey={async () => {
        try {
          const optionsJSON =
            await api.passkeyOptions<
              Parameters<typeof startRegistration>[0]["optionsJSON"]
            >("register");
          const response = await startRegistration({ optionsJSON });
          if (await api.passkeyVerify("register", response)) rememberPasskey();
        } catch {
          // Cancelled: Google still works next time.
        }
        navigate("/", { replace: true });
      }}
      onNotNow={() => navigate("/", { replace: true })}
      onContinue={() => void passkeyLogin()}
      onUseGoogle={() => {
        setNotice(undefined);
        setStep("first");
      }}
    />
  );
}
