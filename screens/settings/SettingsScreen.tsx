import "../../components/rhythm-base/rhythm.css";
import "./SettingsScreen.css";
import { BackIcon } from "../../components/rhythm-base/icons.js";
import { Button } from "../../components/button/Button.js";
import {
  SettingsLinkRow,
  SettingsSection,
  SettingsStepperRow,
  SettingsSwitchRow,
  SettingsValueRow,
} from "../../components/settings-list/SettingsList.js";

export type SettingsScreenProps = {
  /** Ideal day template: "8:30 to 9:30", "around 9:30". */
  gym: string;
  firstMeal: string;
  /** The window opens this long after a log, and the soft reminder comes at its end: "3 h", "4 h". */
  windowOpens: string;
  windowCloses: string;
  gentleAim: string;
  nudges: boolean;
  /** "9 pm", "12:00 am", "5:00 am" */
  bedOfferAfter: string;
  stopNudgesAt: string;
  newDayAt: string;
  /** The steppers and switch show their values but do not change them (nudges are not built yet). */
  readOnly?: boolean;
  onBack?: () => void;
  onWindowOpens?: (delta: -1 | 1) => void;
  onWindowCloses?: (delta: -1 | 1) => void;
  onToggleNudges?: () => void;
  // Your data (ADR 0020).
  /** The privacy notice (the landing page's privacy section). */
  privacyHref?: string;
  /** The export download. */
  exportHref?: string;
  /** Delete account: the row, then a confirmation, then waiting for the server. */
  deleteStep?: DeleteStep;
  /** Why the last delete didn't go through, in plain words. */
  deleteNotice?: string;
  onDeleteStart?: () => void;
  onDeleteConfirm?: () => void;
  onDeleteCancel?: () => void;
  /** Sign out of this phone. True while the server is ending the session. */
  signingOut?: boolean;
  /** Why the last sign out didn't go through, in plain words. */
  signOutNotice?: string;
  onSignOut?: () => void;
  /** The Android app row (ADR 0021): get it, open it, or update it. Absent: no row. */
  androidApp?: { kind: "get" | "open" | "update"; href: string };
  /** Inside the Android app: how its nudge key stands on this visit, in plain words (ADR 0025). */
  nudgeLink?: string;
  /** Inside the Android app, while its nudge key waits: the Connect nudges row (ADR 0025). */
  connectNudges?: { busy: boolean; onConnect: () => void };
};

const ANDROID_ROW = {
  get: {
    label: "Get the Android app",
    footnote:
      "Adds a Log food widget and alarm-style nudges. Installs from here, not the Play Store.",
  },
  open: {
    label: "Open in the Android app",
    footnote: "The app is installed on this phone. Same account, no sign-in.",
  },
  update: {
    label: "New app version",
    footnote: "Download it, then tap Update when Android asks. Your entries stay.",
  },
} as const;

export type DeleteStep = "idle" | "confirm" | "deleting";

/** My rhythm: pushed from Today's sliders button; back returns to Today. */
export function SettingsScreen(p: SettingsScreenProps) {
  return (
    <div className="r-screen">
      <header className="r-settings-head">
        <button
          type="button"
          className="r-bare r-press r-settings-back"
          onClick={p.onBack}
        >
          <BackIcon size={18} />
          Today
        </button>
        <h1 className="r-headline">My rhythm</h1>
        <p className="r-settings-lede">A guide, not a rulebook. Plans move with you.</p>
      </header>
      <main className="r-settings-main">
        <SettingsSection
          title="Ideal day"
          footnote="Your day starts with your first log and ends at bed, not by the clock."
        >
          <SettingsValueRow label="Gym" value={p.gym} />
          <SettingsValueRow label="First meal" value={p.firstMeal} />
        </SettingsSection>
        <SettingsSection
          title="Eating rhythm"
          footnote="Nudge when the window opens, with a 30 min snooze. One softer reminder at the end."
        >
          <SettingsStepperRow
            label="Nudge me after"
            value={p.windowOpens}
            onLess={() => p.onWindowOpens?.(-1)}
            onMore={() => p.onWindowOpens?.(1)}
            disabled={p.readOnly}
          />
          <SettingsStepperRow
            label="Soft reminder at"
            value={p.windowCloses}
            onLess={() => p.onWindowCloses?.(-1)}
            onMore={() => p.onWindowCloses?.(1)}
            disabled={p.readOnly}
          />
          <SettingsValueRow label="Gentle aim" value={p.gentleAim} />
          <SettingsSwitchRow
            label="Nudges"
            on={p.nudges}
            onToggle={p.onToggleNudges}
            disabled={p.readOnly}
          />
        </SettingsSection>
        <SettingsSection
          title="Evening"
          footnote="A log after midnight and before 5 am stays with the day before."
        >
          <SettingsValueRow
            label="Offer “Going to bed” after"
            value={p.bedOfferAfter}
          />
          <SettingsValueRow label="Stop nudges at" value={p.stopNudgesAt} />
          <SettingsValueRow label="New day starts at" value={p.newDayAt} />
        </SettingsSection>
        <SettingsSection
          title="Your data"
          footnote="Export gives you a zip of every entry and photo, any time."
        >
          <SettingsLinkRow label="Privacy" href={p.privacyHref ?? "/privacy"} />
          <SettingsLinkRow label="Export my data" href={p.exportHref} download />
          {(p.deleteStep ?? "idle") === "idle" ? (
            <SettingsLinkRow label="Delete account" onClick={p.onDeleteStart} />
          ) : (
            <div className="r-settings-delete" role="group" aria-label="Delete account">
              <p className="r-settings-delete-title">Delete everything?</p>
              <p className="r-settings-delete-body">
                Every entry, photo and setting leaves Ankr for good. Export first if
                you’d like a copy. Your passkey stays in your phone’s password manager;
                you can remove it there.
              </p>
              {p.deleteNotice && (
                <p className="r-settings-delete-notice" role="alert">
                  {p.deleteNotice}
                </p>
              )}
              <div className="r-settings-delete-actions">
                <Button
                  variant="ink"
                  full
                  disabled={p.deleteStep === "deleting"}
                  onClick={p.onDeleteConfirm}
                >
                  {p.deleteStep === "deleting" ? "Deleting…" : "Delete everything"}
                </Button>
                <Button
                  variant="quiet"
                  full
                  disabled={p.deleteStep === "deleting"}
                  onClick={p.onDeleteCancel}
                >
                  Keep my account
                </Button>
              </div>
            </div>
          )}
        </SettingsSection>
        {(p.androidApp || p.nudgeLink !== undefined || p.connectNudges) && (
          <SettingsSection
            title="Android app"
            footnote={[
              p.androidApp && ANDROID_ROW[p.androidApp.kind].footnote,
              p.nudgeLink && `Nudges: ${p.nudgeLink}.`,
            ]
              .filter(Boolean)
              .join(" ")}
          >
            {p.androidApp && (
              <SettingsLinkRow
                label={ANDROID_ROW[p.androidApp.kind].label}
                href={p.androidApp.href}
              />
            )}
            {p.connectNudges && (
              <SettingsLinkRow
                label={p.connectNudges.busy ? "Connecting…" : "Connect nudges"}
                onClick={p.connectNudges.busy ? undefined : p.connectNudges.onConnect}
              />
            )}
          </SettingsSection>
        )}
        <SettingsSection
          title="This phone"
          footnote="Your entries stay. Sign back in with your fingerprint or Google."
        >
          <SettingsLinkRow
            label={p.signingOut ? "Signing out…" : "Sign out"}
            onClick={p.signingOut ? undefined : p.onSignOut}
          />
          {p.signOutNotice && (
            <p className="r-settings-signout-notice" role="alert">
              {p.signOutNotice}
            </p>
          )}
        </SettingsSection>
      </main>
    </div>
  );
}
