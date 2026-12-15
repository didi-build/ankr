import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DATE_LABEL, ROWS } from "./sample.js";
import { TodayScreen, type TodayScreenProps } from "./TodayScreen.js";

export const screen: ScreenEntry<TodayScreenProps> = {
  id: "today/closed",
  title: "Today: day closed at bed",
  component: TodayScreen,
  props: {
    dateLabel: DATE_LABEL,
    headline: "Day closed",
    sub: "Sleep well. A late snack still counts toward today.",
    rows: ROWS.closed,
  },
};
