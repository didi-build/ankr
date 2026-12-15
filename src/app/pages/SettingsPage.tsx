// My rhythm wired to data. v1 stores only the time zone and the day cutoff (GET /api/settings);
// the eating rhythm shows the rules src/core uses. Nudges are a later milestone, so their switch
// and the window steppers show the current rule and do not change it yet.

import { useNavigate } from "react-router-dom";
import { SettingsScreen } from "../../../screens/settings/SettingsScreen.js";
import { GOING_TO_BED_FROM_MINUTES } from "../../core/day-rules.ts";
import {
  NEXT_WINDOW_CLOSES_AFTER_MS,
  NEXT_WINDOW_OPENS_AFTER_MS,
} from "../../core/entry-rules.ts";
import { HOUR_MS } from "../../core/local-time.ts";
import { useApp } from "../context.tsx";
import { minuteAsClock } from "../view/format.ts";

/** "5:00 am"; with `short`, a time on the hour drops its minutes ("9 pm"). */
const clock = (minute: number, short = false) => {
  const { time, period } = minuteAsClock(minute);
  return `${short ? time.replace(/:00$/, "") : time} ${period}`;
};

export function SettingsPage() {
  const { cutoffMinutes } = useApp();
  const navigate = useNavigate();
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
    />
  );
}
