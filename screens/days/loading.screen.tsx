import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DaysScreen, type DaysScreenProps } from "./DaysScreen.js";
import { DAYS_SAMPLE } from "./sample.js";

export const screen: ScreenEntry<DaysScreenProps> = {
  id: "days/loading",
  title: "Days: the days on their way (placeholder)",
  component: DaysScreen,
  props: { view: "Photos", ...DAYS_SAMPLE, days: [], loading: true },
};
