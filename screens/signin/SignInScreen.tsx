import "../../components/rhythm-base/rhythm.css";
import "./SignInScreen.css";
import { Button } from "../../components/button/Button.js";
import { FingerprintIcon } from "../../components/rhythm-base/icons.js";

export type SignInStep = "first" | "passkey" | "returning";

export type SignInScreenProps = {
  step: SignInStep;
  /** A short message in place of the step's quiet line, for example why Google sign-in failed. */
  notice?: string;
  onGoogle?: () => void;
  onSavePasskey?: () => void;
  onNotNow?: () => void;
  onContinue?: () => void;
  onUseGoogle?: () => void;
};

/** Google the first time on a phone (ADR 0012), then the passkey offer, then "Welcome back". */
export function SignInScreen({ step, notice, ...h }: SignInScreenProps) {
  return (
    <div className="r-screen r-signin">
      {step === "first" && (
        <>
          <div className="r-signin-body r-signin-body--first r-swap">
            <div className="r-signin-mark" aria-hidden="true">
              <span className="ring" />
              <span className="rail" />
              <span className="dot" />
              <span className="live" />
              <span className="next" />
            </div>
            <h1 className="r-signin-title r-rise">Ankr</h1>
            <p className="r-signin-lede">A quiet place to notice your day.</p>
          </div>
          <div className="r-signin-foot r-signin-foot--first">
            <Button variant="outline" size="xl" full onClick={h.onGoogle}>
              <span className="r-signin-g" aria-hidden="true">
                G
              </span>
              Continue with Google
            </Button>
            <p className="r-signin-hint" role={notice ? "status" : undefined}>
              {notice ?? "Only needed the first time on this phone."}
            </p>
          </div>
        </>
      )}
      {step === "passkey" && (
        <>
          <div className="r-signin-body r-swap">
            <span className="r-signin-key r-rise">
              <FingerprintIcon size={44} stroke="#0D6B63" />
            </span>
            <h1 className="r-headline r-rise">Next time, just a glance</h1>
            <p className="r-signin-text">
              Save a passkey on this phone so the app opens with your face or
              fingerprint.
            </p>
          </div>
          <div className="r-signin-foot">
            <Button variant="accent" size="xl" full onClick={h.onSavePasskey}>
              Save passkey
            </Button>
            <Button variant="quiet" size="xl" full onClick={h.onNotNow}>
              Not now
            </Button>
          </div>
        </>
      )}
      {step === "returning" && (
        <>
          <div className="r-signin-body r-swap">
            <span className="r-signin-spin" aria-hidden="true" />
            <h1 className="r-headline r-rise">Welcome back</h1>
            <p className="r-signin-text" role={notice ? "status" : undefined}>
              {notice ?? "Opening with your passkey…"}
            </p>
          </div>
          <div className="r-signin-foot">
            <Button size="xl" full onClick={h.onContinue}>
              Continue
            </Button>
            <Button variant="quiet" size="xl" full onClick={h.onUseGoogle}>
              Use Google instead
            </Button>
          </div>
        </>
      )}
    </div>
  );
}
