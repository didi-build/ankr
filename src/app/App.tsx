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
// The shell reads the settings (`GET /api/settings`), which also proves the session: a 401 shows the
// landing page at / and goes to sign-in anywhere else. On the first run the phone's time zone is
// saved. On a phone that has opened Ankr signed in before, the pages draw without waiting for that
// answer, and Today and Days stay mounted once shown (ADR 0023, ./stage.ts).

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
import { dayFor } from "../core/day-rules.ts";
import { DEFAULT_DAY_CUTOFF_MINUTES } from "../core/types.ts";
import { storedAndroidVersion } from "./android-app.ts";
import { AnkrApi, SignedOutError } from "./api.ts";
import { AppContext, OverlayContext, type AppEnv } from "./context.tsx";
import { DataCache } from "./data-cache.ts";
import { AddPage } from "./pages/AddPage.tsx";
import { DaysPage } from "./pages/DaysPage.tsx";
import { LandingPage } from "./pages/LandingPage.tsx";
import { SettingsPage } from "./pages/SettingsPage.tsx";
import { SignInPage } from "./pages/SignInPage.tsx";
import { TodayPage } from "./pages/TodayPage.tsx";
import { tabPath } from "./pages/tabs.ts";
import { dayQuery, recentDaysQuery, settingsQuery } from "./queries.ts";
import { forgetCutoff, rememberCutoff, rememberedCutoff } from "./remembered-cutoff.ts";
import { runsInstalled, signedOutView } from "./signed-out.ts";
import { newerDeployAvailable } from "./new-version.ts";
import { useRubberBand } from "./rubber-band.ts";
import { KEPT_PAGES, stageSlots, type SlotRole } from "./stage.ts";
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

/** How long after the app opens the other kept page (Today or Days) is prepared, hidden. */
const PREPARE_KEPT_MS = 800;

const noOverlay = () => {};

function slotClass(role: SlotRole, anim: Transition | null): string {
  if (role === "current") return anim ? `app-scr in-${anim}` : "app-scr";
  if (role === "leaving") return `app-scr out-${anim}`;
  if (role === "parked") return "app-scr is-parked";
  return "app-scr";
}

/**
 * The signed-in pages. They show as soon as the day cutoff is known: from the phone's memory of the
 * last settings answer when there is one, else from that answer (ADR 0023). Today's and Days' data
 * is asked for at once, alongside the settings.
 */
function SignedIn({ api }: { api: AnkrApi }) {
  const navigate = useNavigate();
  const { current, previous, anim } = useStage();
  const [overlay, setOverlayState] = useState(false);
  const setOverlay = useCallback((open: boolean) => setOverlayState(open), []);
  const tz = useMemo(() => Intl.DateTimeFormat().resolvedOptions().timeZone, []);
  const [cutoff, setCutoff] = useState<number | null>(() => rememberedCutoff());
  const [signedOut, setSignedOut] = useState(false);
  // One per sign-in: a new sign-in starts with nothing cached.
  const cache = useMemo(() => new DataCache(), []);

  const navigateRef = useRef(navigate);
  navigateRef.current = navigate;
  useEffect(() => {
    let live = true;
    api.settings().then(
      async (settings) => {
        if (!live) return;
        setCutoff(settings.dayCutoffMinutes);
        rememberCutoff(settings.dayCutoffMinutes);
        if (settings.tz === null) {
          await api.putSettings({ tz, dayCutoffMinutes: settings.dayCutoffMinutes });
        }
      },
      (error: unknown) => {
        if (!live) return;
        if (error instanceof SignedOutError) {
          forgetCutoff();
          cache.clear();
          if (signedOutView(window.location.pathname, installedNow()) === "landing") {
            setSignedOut(true);
          } else navigateRef.current("/signin/", { replace: true });
          return;
        }
        // Offline or a server hiccup: carry on with the cutoff already known, or the default.
        setCutoff((known) => known ?? DEFAULT_DAY_CUTOFF_MINUTES);
      },
    );
    return () => {
      live = false;
    };
    // Once per sign-in: `navigate` changes on every page change, so it is read through a ref.
  }, [api, cache, tz]);

  // Ask for Today's and Days' data straight away, in parallel with the settings (with the cutoff
  // known so far; if the settings answer moves the day, the pages ask for the right one).
  useEffect(() => {
    const today = dayFor(Date.now(), tz, cutoff ?? DEFAULT_DAY_CUTOFF_MINUTES);
    cache.prefetch(dayQuery(api, today));
    cache.prefetch(recentDaysQuery(api, today));
    cache.prefetch(settingsQuery(api));
  }, [api, cache, tz, cutoff]);

  // Kept pages (./stage.ts): each is added when first shown, and shortly after opening the other
  // one is prepared too, so the first swipe already finds it drawn.
  const [kept, setKept] = useState<ReadonlySet<string>>(
    () => new Set([current.pathname]),
  );
  if (KEPT_PAGES.includes(current.pathname) && !kept.has(current.pathname)) {
    setKept(new Set([...kept, current.pathname]));
  }
  const ready = cutoff !== null && !signedOut;
  useEffect(() => {
    if (!ready) return;
    const timer = setTimeout(
      () => setKept((k) => new Set([...k, ...KEPT_PAGES])),
      PREPARE_KEPT_MS,
    );
    return () => clearTimeout(timer);
  }, [ready]);

  // The last location each page was shown at, for drawing it while it is not the current page.
  const seen = useRef(new Map<string, Location>());
  seen.current.set(current.pathname, current);

  const env: AppEnv = useMemo(
    () => ({ api, tz, cutoffMinutes: cutoff ?? DEFAULT_DAY_CUTOFF_MINUTES, cache }),
    [api, tz, cutoff, cache],
  );
  // Pull to refresh (./rubber-band.ts): fresh data for every page, and a newer deploy if there is
  // one (the page reloads into it, so Settings can show what the new version brings).
  const refresh = useCallback(async () => {
    const newer = newerDeployAvailable();
    cache.invalidateAll();
    // Let the mounted pages' effects start their requests, then wait for the answers.
    await new Promise((resolve) => setTimeout(resolve, 50));
    await cache.whenIdle();
    if (await newer) window.location.reload();
  }, [cache]);
  useRubberBand(refresh);
  const swipe = usePageSwipe(current.pathname, !overlay && previous === null, (path) =>
    navigate(path, { state: { swiped: true } }),
  );
  if (signedOut) return <LandingPage />;
  if (cutoff === null) return <div className="r-screen" />;
  const tab = TAB_OF[swipe.landing ?? current.pathname];
  const slots = stageSlots({
    current: current.pathname,
    leaving: previous?.pathname ?? null,
    peek: swipe.next,
    kept,
  });
  const locationOf = (path: string, role: SlotRole): Location => {
    if (role === "current") return current;
    if (role === "leaving" && previous !== null) return previous;
    return (
      seen.current.get(path) ?? {
        pathname: path,
        search: "",
        hash: "",
        state: null,
        key: "kept",
      }
    );
  };
  return (
    <AppContext.Provider value={env}>
      <div className="app-stage">
        {slots.map(({ path, role }) => {
          const away = role !== "current";
          return (
            // Keyed by path, in a fixed order (./stage.ts), so a page keeps its state and its DOM
            // whatever role it plays next.
            <div
              key={path}
              className={slotClass(role, anim)}
              style={
                role === "current"
                  ? swipe.currentStyle
                  : role === "peek"
                    ? swipe.nextStyle
                    : undefined
              }
              aria-hidden={away || undefined}
              inert={away}
              {...(role === "current" ? swipe.handlers : {})}
            >
              {/* Only the page in view may hide the nav. */}
              <OverlayContext.Provider value={away ? noOverlay : setOverlay}>
                <Pages location={locationOf(path, role)} />
              </OverlayContext.Provider>
            </div>
          );
        })}
        <div
          className={
            showsNav(current.pathname, overlay) ? "app-nav" : "app-nav is-hidden"
          }
        >
          <NavBar active={tab ?? "today"} onGo={(t) => navigate(tabPath(t))} />
        </div>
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
      cache: new DataCache(),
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
