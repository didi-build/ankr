// My rhythm wired to data. v1 stores only the time zone and the day cutoff (GET /api/settings);
// the eating rhythm shows the rules src/core uses. Nudges are a later milestone, so their switch
// and the window steppers show the current rule and do not change it yet.
//
// Your data (ADR 0020): Privacy opens /privacy, Export is a download link, and Delete account asks
// once more, then deletes on the server, forgets this phone's passkey flag and cached pages, and
// goes to the landing page.
//
// Android app (ADR 0021): one row from androidAppRow(), to get, open or update the Android app.
//
// Sign out (This phone): ends the session on the server, then opens the landing page. It keeps
// the passkey flag, so the next sign-in offers the fingerprint first; the cached app page holds no
// personal data, so it stays.

import { useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import {
  SettingsScreen,
  type DeleteStep,
} from "../../../screens/settings/SettingsScreen.js";
import { GOING_TO_BED_FROM_MINUTES } from "../../core/day-rules.ts";
import {
  NEXT_WINDOW_CLOSES_AFTER_MS,
  NEXT_WINDOW_OPENS_AFTER_MS,
} from "../../core/entry-rules.ts";
import { HOUR_MS } from "../../core/local-time.ts";
import {
  androidAppRow,
  isAndroidAppInstalled,
  isAndroidBrowser,
  storedAndroidVersion,
  type AndroidAppRow,
} from "../android-app.ts";
import { EXPORT_URL, SignedOutError } from "../api.ts";
import { useApp } from "../context.tsx";
import { HAS_PASSKEY_KEY } from "./SignInPage.tsx";
import { minuteAsClock } from "../view/format.ts";

/** "5:00 am"; with `short`, a time on the hour drops its minutes ("9 pm"). */
/** The Android row for this browser; asks Chrome whether the app is installed. */
function useAndroidAppRow(): AndroidAppRow {
  const [row, setRow] = useState<AndroidAppRow>({ kind: "none" });
  useEffect(() => {
    let live = true;
    let appVersion: number | undefined;
    try {
      appVersion = storedAndroidVersion(sessionStorage);
    } catch {
      appVersion = undefined;
    }
    const onAndroid = isAndroidBrowser(navigator.userAgent);
    void (async () => {
      const appInstalled =
        onAndroid &&
        appVersion === undefined &&
        (await isAndroidAppInstalled(navigator));
      if (live) setRow(androidAppRow({ onAndroid, appVersion, appInstalled }));
    })();
    return () => {
      live = false;
    };
  }, []);
  return row;
}

const clock = (minute: number, short = false) => {
  const { time, period } = minuteAsClock(minute);
  return `${short ? time.replace(/:00$/, "") : time} ${period}`;
};

/** Forgets what this phone kept for the deleted account, then opens the landing page. */
async function leaveAfterDelete(): Promise<void> {
  localStorage.removeItem(HAS_PASSKEY_KEY);
  if ("caches" in window) {
    for (const name of await caches.keys()) await caches.delete(name);
  }
  window.location.replace("/");
}

export function SettingsPage() {
  const { api, cutoffMinutes } = useApp();
  const navigate = useNavigate();
  const [deleteStep, setDeleteStep] = useState<DeleteStep>("idle");
  const [deleteNotice, setDeleteNotice] = useState<string>();
  const [signingOut, setSigningOut] = useState(false);
  const [signOutNotice, setSignOutNotice] = useState<string>();
  const android = useAndroidAppRow();

  const signOut = async () => {
    setSigningOut(true);
    setSignOutNotice(undefined);
    try {
      await api.signOut();
    } catch (error) {
      // Already signed out (a 401) is the outcome we wanted; anything else is worth retrying.
      if (!(error instanceof SignedOutError)) {
        setSigningOut(false);
        setSignOutNotice("Couldn’t sign out just now. Please try again.");
        return;
      }
    }
    window.location.replace("/");
  };

  const confirmDelete = async () => {
    setDeleteStep("deleting");
    setDeleteNotice(undefined);
    try {
      await api.deleteAccount();
      await leaveAfterDelete();
    } catch (error) {
      // Signed out meanwhile: the account can't be reached from here, so start again at sign-in.
      if (error instanceof SignedOutError) {
        window.location.replace("/signin/");
        return;
      }
      setDeleteStep("confirm");
      setDeleteNotice("That didn’t finish. Please try again to remove the rest.");
    }
  };

  return (
    <SettingsScreen
      gym="8:30 to 9:30"
      firstMeal="around 9:30"
      windowOpens={`${NEXT_WINDOW_OPENS_AFTER_MS / HOUR_MS} h`}
      windowCloses={`${NEXT_WINDOW_CLOSES_AFTER_MS / HOUR_MS} h`}
      gentleAim="3 meals, 2 snacks"
      nudges={false}
      bedOfferAfter={clock(GOING_TO_BED_FROM_MINUTES, true)}
      stopNudgesAt="12:00 am"
      newDayAt={clock(cutoffMinutes)}
      readOnly
      onBack={() => navigate("/")}
      privacyHref="/privacy"
      exportHref={EXPORT_URL}
      deleteStep={deleteStep}
      deleteNotice={deleteNotice}
      onDeleteStart={() => setDeleteStep("confirm")}
      onDeleteCancel={() => {
        setDeleteStep("idle");
        setDeleteNotice(undefined);
      }}
      onDeleteConfirm={() => void confirmDelete()}
      signingOut={signingOut}
      signOutNotice={signOutNotice}
      onSignOut={() => void signOut()}
      androidApp={android.kind === "none" ? undefined : android}
    />
  );
}
