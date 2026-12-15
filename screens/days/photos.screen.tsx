import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DaysScreen, type DaysScreenProps } from "./DaysScreen.js";
import { DAYS_SAMPLE } from "./sample.js";

export const screen: ScreenEntry<DaysScreenProps> = {
  id: "days/photos",
  title: "Days: photos, one strip per day",
  component: DaysScreen,
  props: { view: "Photos", ...DAYS_SAMPLE },
};
