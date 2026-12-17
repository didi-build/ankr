// Today wired to data: the day a log right now counts for, drawn at once from the shared cache and
// refreshed behind it (ADR 0023), re-shaped each minute so the countdown moves.

import { useEffect, useRef, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { TodayScreen } from "../../../screens/today/TodayScreen.js";
import { dayFor } from "../../core/day-rules.ts";
import { useApp, useMinuteClock, useOverlay } from "../context.tsx";
import { nudgeChannel } from "../nudge-channel.ts";
import { dayQuery } from "../queries.ts";
import { useLoad, useSignedOutGuard } from "../use-load.ts";
import { bedDayFrom } from "../view/bed-link.ts";
import { dayLabel } from "../view/format.ts";
import { nudgeMessage } from "../view/nudges.ts";
import { buildToday } from "../view/today.ts";
import { tabPath } from "./tabs.ts";
import { useSplashReady } from "../splash.ts";

export function TodayPage() {
  const { api, tz, cutoffMinutes } = useApp();
  const clock = useMinuteClock();
  const navigate = useNavigate();
  const guard = useSignedOutGuard();
  const guardRef = useRef(guard);
  guardRef.current = guard;
  const day = dayFor(clock.now(), tz, cutoffMinutes);
  const [loaded, reload] = useLoad(dayQuery(api, day));
  // The splash leaves once the day has arrived (or failed: the screen says so) (ADR 0024).
  useSplashReady(loaded.state !== "loading");
  const [openId, setOpenId] = useState<string | null>(null);
  const [closing, setClosing] = useState(false);
  useOverlay(openId !== null && !closing);

  // Every fresh answer for the day (app opened, back from a log, day closed) refreshes the nudges
  // the Android app rings (ADR 0022).
  const data = loaded.state === "ready" ? loaded.data : null;
  useEffect(() => {
    if (data) nudgeChannel.send(nudgeMessage(data, tz, cutoffMinutes, Date.now()));
  }, [data, tz, cutoffMinutes]);

  // A nudge's Going to bed opens /?bed=<day>: close that day, then drop the link so a reload
  // doesn't close it again.
  const { search } = useLocation();
  const bedDay = bedDayFrom(search);
  const closedFromLink = useRef<string | null>(null);
  useEffect(() => {
    if (bedDay === null || closedFromLink.current === bedDay) return;
    closedFromLink.current = bedDay;
    navigate("/", { replace: true });
    api.closeDay(bedDay).then(reload, guardRef.current);
  }, [bedDay, api, navigate, reload]);

  if (loaded.state !== "ready") {
    // The date is known before the data: only the headline and the timeline wait, as placeholders.
    const failed = loaded.state === "failed";
    return (
      <TodayScreen
        dateLabel={dayLabel(day)}
        headline={failed ? "Can’t reach Ankr" : ""}
        sub={
          failed
            ? "Check your connection. Ankr tries again when you come back to it."
            : undefined
        }
        rows={[]}
        loading={!failed}
        nav={false}
        onNav={(tab) => navigate(tabPath(tab))}
        onSettings={() => navigate("/settings")}
      />
    );
  }

  const view = buildToday(loaded.data, tz, cutoffMinutes, clock);
  const startIndex = view.pages.findIndex((p) => p.id === openId);
  return (
    <TodayScreen
      dateLabel={view.dateLabel}
      headline={view.headline}
      countdown={view.countdown}
      sub={view.sub}
      showBed={view.showBed}
      rows={view.rows}
      pager={
        startIndex >= 0 ? { entries: view.pages, startIndex, animate: true } : undefined
      }
      nav={false}
      onOpenEntry={(id) => {
        setClosing(false);
        setOpenId(id);
      }}
      onPagerClosing={() => setClosing(true)}
      onClosePager={() => setOpenId(null)}
      onLogFood={() => navigate("/add")}
      onGoingToBed={() => {
        api.closeDay(day).then(reload, guard);
      }}
      onSettings={() => navigate("/settings")}
      onNav={(tab) => navigate(tabPath(tab))}
    />
  );
}
