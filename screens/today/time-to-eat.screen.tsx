import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DATE_LABEL, ROWS } from "./sample.js";
import { TodayScreen, type TodayScreenProps } from "./TodayScreen.js";

export const screen: ScreenEntry<TodayScreenProps> = {
  id: "today/time-to-eat",
  title: "Today: the window is open",
  component: TodayScreen,
  props: {
    dateLabel: DATE_LABEL,
    headline: "Snack time",
    sub: "Window’s open until about 4:10. No rush.",
    rows: ROWS.timeToEat,
  },
};
