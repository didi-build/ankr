// The nudge timings from Settings › Nudges (ADR 0027), for Today's countdown, the saved screen
// and Days' rhythm note, so they match the nudges the phone rings. Read from the shared settings
// answer (the shell prefetches it); until it arrives, the defaults (3 h and 4 h). Never blocks.

import { alertsFrom, nudgeTiming, type NudgeTiming } from "../core/alerts.ts";
import { useApp } from "./context.tsx";
import { settingsQuery } from "./queries.ts";
import { useLoad } from "./use-load.ts";

export function useNudgeTiming(): NudgeTiming {
  const { api } = useApp();
  const [settings] = useLoad(settingsQuery(api));
  return nudgeTiming(
    alertsFrom(settings.state === "ready" ? settings.data.alerts : null),
  );
}
