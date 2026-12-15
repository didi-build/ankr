// The app shell: routes, the shared settings, and the screen transitions from the Rhythm
// prototype (tabs slide, Settings pushes and pops).
//
//   /            Today (what opening the app shows)
//   /add         Add (the Log food shortcut opens it directly)
//   /days        Days
//   /settings    My rhythm
//   /signin/     Sign-in (the Google routes send the phone back here)
//
// Before the signed-in pages show, the shell reads the settings (`GET /api/settings`), which also
// proves the session: a 401 goes to sign-in. On the first run the phone's time zone is saved.

import { useEffect, useMemo, useRef, useState } from "react";
import { Navigate, Route, Routes, useLocation, useNavigate } from "react-router-dom";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../core/types.ts";
import { AnkrApi, SignedOutError } from "./api.ts";
import { AppContext, type AppEnv } from "./context.tsx";
import { AddPage } from "./pages/AddPage.tsx";
import { DaysPage } from "./pages/DaysPage.tsx";
import { SettingsPage } from "./pages/SettingsPage.tsx";
import { SignInPage } from "./pages/SignInPage.tsx";
import { TodayPage } from "./pages/TodayPage.tsx";
import { transitionFor } from "./transitions.ts";
import "./app.css";

function useTransitionClass(): string {
  const { pathname } = useLocation();
  const previous = useRef(pathname);
  const [cls, setCls] = useState("");
  useEffect(() => {
    if (previous.current !== pathname)
      setCls(transitionFor(previous.current, pathname));
    previous.current = pathname;
  }, [pathname]);
  return cls;
}

/** The signed-in pages, once the settings are known. */
function SignedIn({ api }: { api: AnkrApi }) {
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const transition = useTransitionClass();
  const tz = useMemo(() => Intl.DateTimeFormat().resolvedOptions().timeZone, []);
  const [cutoff, setCutoff] = useState<number | null>(null);

  useEffect(() => {
    let live = true;
    api.settings().then(
      async (settings) => {
        if (!live) return;
        setCutoff(settings.dayCutoffMinutes);
        if (settings.tz === null) {
          await api.putSettings({ tz, dayCutoffMinutes: settings.dayCutoffMinutes });
        }
      },
      (error: unknown) => {
        if (!live) return;
        if (error instanceof SignedOutError) navigate("/signin/", { replace: true });
        // Offline or a server hiccup: carry on with the default cutoff.
        else setCutoff(DEFAULT_DAY_CUTOFF_MINUTES);
      },
    );
    return () => {
      live = false;
    };
  }, [api, tz, navigate]);

  const env: AppEnv = useMemo(
    () => ({ api, tz, cutoffMinutes: cutoff ?? DEFAULT_DAY_CUTOFF_MINUTES }),
    [api, tz, cutoff],
  );
  if (cutoff === null) return <div className="r-screen" />;
  return (
    <AppContext.Provider value={env}>
      <div key={pathname} className={`app-page ${transition}`}>
        <Routes>
          <Route path="/" element={<TodayPage />} />
          <Route path="/add" element={<AddPage />} />
          <Route path="/days" element={<DaysPage />} />
          <Route path="/settings" element={<SettingsPage />} />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </div>
    </AppContext.Provider>
  );
}

export function App() {
  const api = useMemo(() => new AnkrApi((input, init) => fetch(input, init)), []);
  const signIn = useMemo(
    () => ({
      api,
      tz: Intl.DateTimeFormat().resolvedOptions().timeZone,
      cutoffMinutes: DEFAULT_DAY_CUTOFF_MINUTES,
    }),
    [api],
  );
  return (
    <Routes>
      <Route
        path="/signin/*"
        element={
          <AppContext.Provider value={signIn}>
            <SignInPage />
          </AppContext.Provider>
        }
      />
      <Route path="*" element={<SignedIn api={api} />} />
    </Routes>
  );
}
