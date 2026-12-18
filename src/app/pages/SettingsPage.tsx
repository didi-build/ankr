// My rhythm and its Account sheet, wired to data (ADR 0027).
//
// My rhythm: the nudge settings come with `GET /api/settings` and each change is saved at once
// (`PUT /api/alerts`); the Android app reads them with its next nudge list. A change shows straight
// away; if it doesn't save, it goes back and the page says so. Inside the Android app (from
// version 19, which reports its permissions) turning Notifications or Alarms on without Android's
// permission asks for it first through the app (`ankr://permission/...`). The app then reopens
// Settings with its new permissions, and the tap is applied only if Android said yes. Your day
// still shows the ideal day template and the rules src/core uses.
//
// Account (the person button): the Google name and photo (`GET /api/account`), Your data
// (ADR 0020), Developer (the Android app row from androidAppRow(), Test nudge, Developer log),
// Sign out, and the staged Delete account.
//
// Sign out ends the session on the server, then opens the landing page. It keeps the passkey flag,
// so the next sign-in offers the fingerprint first. Delete account deletes on the server, forgets
// this phone's passkey flag and cached pages, and goes to the landing page.

import { useCallback, useEffect, useRef, useState } from "react";
import { useNavigate } from "react-router-dom";
import { AccountSheet } from "../../../screens/settings/AccountSheet.js";
import {
  SettingsScreen,
  type RhythmSwitch,
} from "../../../screens/settings/SettingsScreen.js";
import { alertsFrom, type AlertSettings } from "../../core/alerts.ts";
import { GOING_TO_BED_FROM_MINUTES } from "../../core/day-rules.ts";
import {
  androidPermissionUrl,
  storedAndroidPerms,
  type AndroidAppRow,
  type AndroidPermission,
} from "../android-app.ts";
import { EXPORT_URL, SignedOutError } from "../api.ts";
import { useApp } from "../context.tsx";
import { accountQuery, settingsQuery } from "../queries.ts";
import { forgetCutoff } from "../remembered-cutoff.ts";
import { useSplashReady } from "../splash.ts";
import { useAndroidAppRow } from "../use-android-app-row.ts";
import { useLoad, useSignedOutGuard } from "../use-load.ts";
import { minuteAsClock } from "../view/format.ts";
import {
  parsePendingAsk,
  permissionToAsk,
  resolvePendingAsk,
  rhythmSwitches,
  stepped,
  toggled,
  type PendingAsk,
} from "../view/rhythm.ts";
import { HAS_PASSKEY_KEY } from "./SignInPage.tsx";

/** "5:00 am"; with `short`, a time on the hour drops its minutes ("9 pm"). */
const clock = (minute: number, short = false) => {
  const { time, period } = minuteAsClock(minute);
  return `${short ? time.replace(/:00$/, "") : time} ${period}`;
};

/** localStorage: a switch tap waiting on Android's permission answer (not personal data). */
const PENDING_ASK_KEY = "ankr.pendingPermissionAsk";
/** The sheet's exit, before it is removed (AccountSheet.css). */
const SHEET_EXIT_MS = 220;

/** Forgets what this phone kept for the deleted account, then opens the landing page. */
async function leaveAfterDelete(): Promise<void> {
  localStorage.removeItem(HAS_PASSKEY_KEY);
  forgetCutoff();
  if ("caches" in window) {
    for (const name of await caches.keys()) await caches.delete(name);
  }
  window.location.replace("/");
}

function readPerms(): ReadonlySet<AndroidPermission> | undefined {
  try {
    return storedAndroidPerms(sessionStorage);
  } catch {
    return undefined;
  }
}

function takePendingAsk(): PendingAsk | null {
  try {
    const pending = parsePendingAsk(localStorage.getItem(PENDING_ASK_KEY));
    localStorage.removeItem(PENDING_ASK_KEY);
    return pending;
  } catch {
    return null;
  }
}

/** The Android row in Account › Developer, in the sheet's words. */
function androidAppProps(row: AndroidAppRow) {
  switch (row.kind) {
    case "get":
      return { androidApp: { value: "Get it", href: row.href } };
    case "open":
      return { androidApp: { value: "Open in the app", href: row.href } };
    case "update":
      return { androidApp: { value: "New version", href: row.href } };
    case "current":
      return {
        androidApp: { value: `v${row.version}, up to date` },
        testNudgeHref: row.testNudgeHref,
        devLogHref: row.devLogHref,
        appVersion: `v${row.version}`,
      };
    case "none":
      return {};
  }
}

export function SettingsPage() {
  const { api, cache, cutoffMinutes } = useApp();
  const navigate = useNavigate();
  const guard = useSignedOutGuard();
  const [settings] = useLoad(settingsQuery(api));
  const [account] = useLoad(accountQuery(api));
  useSplashReady(true);
  const android = useAndroidAppRow();
  const [perms] = useState(readPerms);

  // My rhythm: what the screen shows, saved in order; a failed save goes back to the last saved.
  const [draft, setDraft] = useState<AlertSettings | null>(null);
  const [saveNotice, setSaveNotice] = useState<string>();
  const saved = useRef<AlertSettings | null>(null);
  const queue = useRef<Promise<void>>(Promise.resolve());
  const loadedAlerts =
    settings.state === "ready" ? alertsFrom(settings.data.alerts) : null;
  if (saved.current === null && loadedAlerts) saved.current = loadedAlerts;
  const alerts = draft ?? loadedAlerts;

  const save = useCallback(
    (next: AlertSettings) => {
      setDraft(next);
      setSaveNotice(undefined);
      queue.current = queue.current.then(async () => {
        try {
          await api.putAlerts(next);
          saved.current = next;
          // Today, Add and Days read the timings from the shared settings answer.
          cache.load(settingsQuery(api)).catch(() => undefined);
        } catch (error) {
          guard(error);
          setDraft(saved.current);
          setSaveNotice("Couldn’t save that just now. Please try again.");
        }
      });
    },
    [api, cache, guard],
  );

  // Back from Android's permission step: apply the tap if Android said yes.
  const pendingHandled = useRef(false);
  useEffect(() => {
    if (pendingHandled.current || !loadedAlerts) return;
    pendingHandled.current = true;
    const which = resolvePendingAsk(takePendingAsk(), perms, Date.now());
    if (which) save(toggled(loadedAlerts, which));
  }, [loadedAlerts, perms, save]);

  const askAndroid = (which: RhythmSwitch, channel: "notifications" | "alarms") => {
    try {
      const pending: PendingAsk = { which, channel, at: Date.now() };
      localStorage.setItem(PENDING_ASK_KEY, JSON.stringify(pending));
    } catch {
      // Storage blocked: Android still asks; the switch stays off until tapped again.
    }
    window.location.href = androidPermissionUrl(channel);
  };

  const onToggle = (which: RhythmSwitch) => {
    if (!alerts) return;
    const channel = permissionToAsk(alerts, which, perms);
    if (channel) askAndroid(which, channel);
    else save(toggled(alerts, which));
  };

  // Account sheet.
  const [sheet, setSheet] = useState<"closed" | "open" | "closing">("closed");
  const closeSheet = useCallback(() => {
    setSheet((s) => (s === "open" ? "closing" : s));
    setTimeout(() => setSheet("closed"), SHEET_EXIT_MS);
  }, []);
  useEffect(() => {
    if (sheet !== "open") return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") closeSheet();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [sheet, closeSheet]);

  const [signingOut, setSigningOut] = useState(false);
  const [signOutNotice, setSignOutNotice] = useState<string>();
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
    forgetCutoff();
    window.location.replace("/");
  };

  const [deleting, setDeleting] = useState(false);
  const [deleteNotice, setDeleteNotice] = useState<string>();
  const deleteAccount = async () => {
    setDeleting(true);
    setDeleteNotice(undefined);
    try {
      await api.deleteAccount();
      await leaveAfterDelete();
    } catch (error) {
      // Signed out meanwhile: the account can't be reached from here, so start again at sign-in.
      if (error instanceof SignedOutError) {
        forgetCutoff();
        window.location.replace("/signin/");
        return;
      }
      setDeleting(false);
      setDeleteNotice("That didn’t finish. Please try again to remove the rest.");
    }
  };

  const who = account.state === "ready" ? account.data : null;
  const person = {
    name: who?.name ?? who?.email ?? "",
    pictureUrl: who?.pictureUrl ?? undefined,
  };
  const switches = rhythmSwitches(alerts ?? alertsFrom(null), perms);

  return (
    <SettingsScreen
      person={person}
      onOpenAccount={() => setSheet("open")}
      onBack={() => navigate("/")}
      {...switches}
      stopNudgesAt={clock(alerts?.stopAtMinutes ?? 0)}
      notificationSound="Soft chime"
      alarmSound="Ship’s bell"
      onToggle={onToggle}
      onStep={(which, delta) => alerts && save(stepped(alerts, which, delta))}
      onGrant={(channel) => {
        window.location.href = androidPermissionUrl(channel);
      }}
      saveNotice={
        saveNotice ??
        (settings.state === "failed"
          ? "Can’t reach Ankr. Your settings show once you’re back online."
          : undefined)
      }
      gym="8:30 to 9:30"
      firstMeal="around 9:30"
      gentleAim="3 meals, 2 snacks"
      bedOfferAfter={clock(GOING_TO_BED_FROM_MINUTES, true)}
      newDayAt={clock(cutoffMinutes)}
    >
      {sheet !== "closed" && (
        <AccountSheet
          person={person}
          closing={sheet === "closing"}
          onClose={closeSheet}
          exportHref={EXPORT_URL}
          privacyHref="/privacy"
          {...androidAppProps(android)}
          signingOut={signingOut}
          signOutNotice={signOutNotice}
          onSignOut={() => void signOut()}
          deleting={deleting}
          deleteNotice={deleteNotice}
          onDelete={() => void deleteAccount()}
        />
      )}
    </SettingsScreen>
  );
}
