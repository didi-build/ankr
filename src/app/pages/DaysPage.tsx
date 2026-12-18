// Days wired to data: the last four weeks of days with logs as photo strips, and this week as
// trends. Tapping a log opens its bottom sheet.

import { useState } from "react";
import { useNavigate } from "react-router-dom";
import { DaysScreen, type DaysView } from "../../../screens/days/DaysScreen.js";
import { dayFor } from "../../core/day-rules.ts";
import { useApp, useMinuteClock, useOverlay } from "../context.tsx";
import { recentDaysQuery } from "../queries.ts";
import { useLoad } from "../use-load.ts";
import { buildSheet, buildStrips, buildSummary, buildWeek } from "../view/days.ts";
import { useNudgeTiming } from "../use-nudge-timing.ts";
import { tabPath } from "./tabs.ts";
import { useSplashReady } from "../splash.ts";

export function DaysPage() {
  const { api, tz, cutoffMinutes } = useApp();
  const timing = useNudgeTiming();
  const clock = useMinuteClock();
  const navigate = useNavigate();
  const today = dayFor(clock.now(), tz, cutoffMinutes);
  const [loaded] = useLoad(recentDaysQuery(api, today));
  useSplashReady(loaded.state !== "loading");
  const [view, setView] = useState<DaysView>("Photos");
  const [openId, setOpenId] = useState<string | null>(null);
  const [closing, setClosing] = useState(false);
  useOverlay(openId !== null && !closing);

  const days = loaded.state === "ready" ? loaded.data : [];
  const open = days.flatMap((d) => d.entries).find((e) => e.id === openId);
  return (
    <DaysScreen
      view={view}
      days={buildStrips(days, today, tz, cutoffMinutes)}
      week={buildWeek(days, today, tz, cutoffMinutes)}
      summary={buildSummary(days, today, tz, cutoffMinutes, timing)}
      loading={loaded.state === "loading"}
      sheet={open ? buildSheet(open, tz) : undefined}
      onView={setView}
      nav={false}
      onOpenLog={(id) => {
        setClosing(false);
        setOpenId(id);
      }}
      onSheetClosing={() => setClosing(true)}
      onCloseSheet={() => setOpenId(null)}
      onNav={(tab) => navigate(tabPath(tab))}
    />
  );
}
