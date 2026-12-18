import { useRef } from "react";

import "../../components/rhythm-base/rhythm.css";
import "./AccountSheet.css";
import { DeleteAccountButton } from "../../components/delete-account/DeleteAccountButton.js";
import { PersonAvatar } from "../../components/person-button/PersonButton.js";
import {
  SettingsLinkRow,
  SettingsSection,
  SettingsTextRow,
} from "../../components/settings-list/SettingsList.js";
import { useSheetDrag } from "./sheet-drag.js";

export type AccountSheetProps = {
  /** Their Google name (or email when Google gave none) and profile photo. */
  person: { name: string; pictureUrl?: string };
  /** Closing: the sheet slides down before it goes. */
  closing?: boolean;
  onClose?: () => void;

  // Your data (ADR 0020).
  exportHref?: string;
  privacyHref?: string;

  // Developer (ADR 0027). Without any of these, no Developer section.
  /** The Android app: its version, or the way to get or update it. */
  androidApp?: { value: string; href?: string };
  /** Inside the Android app: ring a test nudge in 10 seconds (`ankr://test-nudge`). */
  testNudgeHref?: string;
  /** Inside the Android app: recent nudge steps and the last crash (`ankr://dev-log`). */
  devLogHref?: string;

  /** Sign out of this phone: one tap. True while the server ends the session. */
  signingOut?: boolean;
  signOutNotice?: string;
  onSignOut?: () => void;

  deleting?: boolean;
  deleteNotice?: string;
  onDelete?: () => void;

  /** "v19" inside the Android app, for the footer. */
  appVersion?: string;
};

/** Account: the sheet behind My rhythm's person button (Settings canvas, C3_Account). */
export function AccountSheet(p: AccountSheetProps) {
  const developer = p.androidApp || p.testNudgeHref || p.devLogHref;
  const sheet = useRef<HTMLDivElement>(null);
  const list = useRef<HTMLElement>(null);
  const scrim = useRef<HTMLButtonElement>(null);
  useSheetDrag(sheet, list, scrim, p.onClose, !p.closing);
  return (
    <div className={p.closing ? "r-acct is-closing" : "r-acct"}>
      <button
        type="button"
        ref={scrim}
        className="r-acct-scrim"
        aria-label="Close Account"
        tabIndex={-1}
        onClick={p.onClose}
      />
      <div
        ref={sheet}
        className="r-acct-sheet"
        role="dialog"
        aria-modal="true"
        aria-label="Account"
      >
        <header className="r-acct-head">
          <button
            type="button"
            className="r-acct-grip"
            aria-label="Close Account"
            onClick={p.onClose}
          >
            <span />
          </button>
          <h1 className="r-headline">Account</h1>
        </header>
        <main ref={list} className="r-acct-main">
          <div className="r-acct-who">
            <PersonAvatar {...p.person} size={64} />
            <span className="r-acct-who-text">
              <span className="r-acct-name">{p.person.name}</span>
              <span className="r-acct-via">Signed in with Google</span>
            </span>
          </div>

          <SettingsSection title="Your data">
            <SettingsLinkRow label="Export my data" href={p.exportHref} download />
            <SettingsLinkRow label="Privacy" href={p.privacyHref ?? "/privacy"} />
          </SettingsSection>

          {developer && (
            <SettingsSection title="Developer">
              {p.androidApp &&
                (p.androidApp.href ? (
                  <SettingsLinkRow
                    label="Android app"
                    value={p.androidApp.value}
                    href={p.androidApp.href}
                  />
                ) : (
                  <SettingsTextRow label="Android app" value={p.androidApp.value} />
                ))}
              {p.testNudgeHref && (
                <SettingsLinkRow
                  label="Test nudge"
                  hint="Rings in 10 seconds, with your alarm settings."
                  href={p.testNudgeHref}
                />
              )}
              {p.devLogHref && (
                <SettingsLinkRow label="Developer log" href={p.devLogHref} />
              )}
            </SettingsSection>
          )}

          <button
            type="button"
            className="r-acct-signout r-press"
            disabled={p.signingOut}
            onClick={p.onSignOut}
          >
            {p.signingOut ? "Signing out…" : "Sign out"}
          </button>
          {p.signOutNotice && (
            <p className="r-acct-notice" role="alert">
              {p.signOutNotice}
            </p>
          )}
          <DeleteAccountButton
            deleting={p.deleting}
            notice={p.deleteNotice}
            onDelete={p.onDelete}
          />
          <p className="r-acct-foot">
            {p.appVersion
              ? `Signing out keeps your entries. Ankr app ${p.appVersion}`
              : "Signing out keeps your entries."}
          </p>
        </main>
      </div>
    </div>
  );
}
