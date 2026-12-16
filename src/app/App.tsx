// The app shell: routes, the shared settings, the shared bottom nav, and the page transitions from
// the Rhythm prototype (Main.dc.html): during a page change the old page stays mounted for its exit
// while the new one enters, tabs slide, Settings pushes and pops, and the nav stays put with its
// thumb sliding between tabs.
//
//   /            Today when signed in; when signed out, the landing page in a browser tab and
//                sign-in in the installed app (./signed-out.ts)
//   /add         Add (the Log food shortcut opens it directly)
//   /days        Days
//   /settings    My rhythm
//   /signin/     Sign-in (the Google routes send the phone back here)
//   /privacy     The landing page at its privacy section, signed in or not
//
// Before the signed-in pages show, the shell reads the settings (`GET /api/settings`), which also
// proves the session: a 401 shows the landing page at / and goes to sign-in anywhere else. On the first run the phone's time zone is saved.

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  Navigate,
  Route,
  Routes,
  useLocation,
  useNavigate,
  type Location,
} from "react-router-dom";
import { NavBar, type Tab } from "../../components/nav-bar/NavBar.js";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../core/types.ts";
import { storedAndroidVersion } from "./android-app.ts";
import { AnkrApi, SignedOutError } from "./api.ts";
import { AppContext, OverlayContext, type AppEnv } from "./context.tsx";
import { AddPage } from "./pages/AddPage.tsx";
import { DaysPage } from "./pages/DaysPage.tsx";
import { LandingPage } from "./pages/LandingPage.tsx";
import { SettingsPage } from "./pages/SettingsPage.tsx";
import { SignInPage } from "./pages/SignInPage.tsx";
import { TodayPage } from "./pages/TodayPage.tsx";
import { tabPath } from "./pages/tabs.ts";
import { runsInstalled, signedOutView } from "./signed-out.ts";
import { usePageSwipe } from "./swipe.ts";
import { EXIT_MS, showsNav, transitionFor, type Transition } from "./transitions.ts";
import "./app.css";

/** Ankr is running as an installed app (home-screen web app or the Android app). */
function installedNow(): boolean {
  let androidAppVersion: number | undefined;
  try {
    androidAppVersion = storedAndroidVersion(sessionStorage);
  } catch {
    androidAppVersion = undefined;
  }
  return runsInstalled({
    standalone: window.matchMedia?.("(display-mode: standalone)").matches ?? false,
    androidAppVersion,
    referrer: document.referrer,
  });
}

type Stage = { current: Location; previous: Location | null; anim: Transition | null };

/**
 * The page on screen and, for EXIT_MS after a change, the page leaving. Worked out during render
 * (not in an effect), so the new page's first frame already has its enter class.
 */
function useStage(): Stage {
  const location = useLocation();
  const [stage, setStage] = useState<Stage>({
    current: location,
    previous: null,
    anim: null,
  });
  if (location.key !== stage.current.key) {
    const moved = location.pathname !== stage.current.pathname;
    // A swipe has already moved the pages into place: arrive without another transition.
    const swiped = (location.state as { swiped?: boolean } | null)?.swiped === true;
    setStage(
      moved && !swiped
        ? {
            current: location,
            previous: stage.current,
            anim: transitionFor(stage.current.pathname, location.pathname),
          }
        : { current: location, previous: null, anim: moved ? null : stage.anim },
    );
  }
  useEffect(() => {
    if (stage.previous === null) return;
    const timer = setTimeout(
      () => setStage((s) => ({ ...s, previous: null, anim: null })),
      EXIT_MS,
    );
    return () => clearTimeout(timer);
  }, [stage.previous]);
  return stage;
}

const TAB_OF: Record<string, Tab> = { "/": "today", "/add": "add", "/days": "days" };

function Pages({ location }: { location: Location }) {
  return (
    <Routes location={location}>
      <Route path="/" element={<TodayPage />} />
      <Route path="/add" element={<AddPage />} />
      <Route path="/days" element={<DaysPage />} />
      <Route path="/settings" element={<SettingsPage />} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}

/** The signed-in pages, once the settings are known. */
function SignedIn({ api }: { api: AnkrApi }) {
  const navigate = useNavigate();
  const { current, previous, anim } = useStage();
  const [overlay, setOverlayState] = useState(false);
  const setOverlay = useCallback((open: boolean) => setOverlayState(open), []);
  const tz = useMemo(() => Intl.DateTimeFormat().resolvedOptions().timeZone, []);
  const [cutoff, setCutoff] = useState<number | null>(null);
  const [signedOut, setSignedOut] = useState(false);

  const navigateRef = useRef(navigate);
  navigateRef.current = navigate;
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
        if (error instanceof SignedOutError) {
          if (signedOutView(window.location.pathname, installedNow()) === "landing") {
            setSignedOut(true);
          } else navigateRef.current("/signin/", { replace: true });
          return;
        }
        // Offline or a server hiccup: carry on with the default cutoff.
        setCutoff(DEFAULT_DAY_CUTOFF_MINUTES);
      },
    );
    return () => {
      live = false;
    };
    // Once per sign-in: `navigate` changes on every page change, so it is read through a ref.
  }, [api, tz]);

  const env: AppEnv = useMemo(
    () => ({ api, tz, cutoffMinutes: cutoff ?? DEFAULT_DAY_CUTOFF_MINUTES }),
    [api, tz, cutoff],
  );
  const swipe = usePageSwipe(current.pathname, !overlay && previous === null, (path) =>
    navigate(path, { state: { swiped: true } }),
  );
  const peek = useMemo<Location | null>(
    () =>
      swipe.next === null
        ? null
        : { pathname: swipe.next, search: "", hash: "", state: null, key: "swipe" },
    [swipe.next],
  );
  if (signedOut) return <LandingPage />;
  if (cutoff === null) return <div className="r-screen" />;
  const tab = TAB_OF[swipe.landing ?? current.pathname];
  return (
    <AppContext.Provider value={env}>
      <OverlayContext.Provider value={setOverlay}>
        <div className="app-stage">
          {previous !== null && (
            // The same key (its path) as when it was the current page, so React keeps it as it was.
            <div
              key={previous.pathname}
              className={`app-scr out-${anim}`}
              aria-hidden="true"
              inert
            >
              <Pages location={previous} />
            </div>
          )}
          {peek !== null && (
            // Keyed by its path, like the current page, so when the swipe lands React keeps this
            // page as it is (data loaded, scroll kept) instead of mounting it again.
            <div
              key={peek.pathname}
              className="app-scr"
              style={swipe.nextStyle}
              aria-hidden="true"
              inert
            >
              <Pages location={peek} />
            </div>
          )}
          <div
            key={current.pathname}
            className={anim ? `app-scr in-${anim}` : "app-scr"}
            style={swipe.currentStyle}
            {...swipe.handlers}
          >
            <Pages location={current} />
          </div>
          <div
            className={
              showsNav(current.pathname, overlay) ? "app-nav" : "app-nav is-hidden"
            }
          >
            <NavBar active={tab ?? "today"} onGo={(t) => navigate(tabPath(t))} />
          </div>
        </div>
      </OverlayContext.Provider>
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
      <Route path="/privacy" element={<LandingPage focus="privacy" />} />
      <Route path="*" element={<SignedIn api={api} />} />
    </Routes>
  );
}
