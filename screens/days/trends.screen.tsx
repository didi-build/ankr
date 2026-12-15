import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DaysScreen, type DaysScreenProps } from "./DaysScreen.js";
import { DAYS_SAMPLE } from "./sample.js";

export const screen: ScreenEntry<DaysScreenProps> = {
  id: "days/trends",
  title: "Days: trends for the week",
  component: DaysScreen,
  props: { view: "Trends", ...DAYS_SAMPLE },
};
