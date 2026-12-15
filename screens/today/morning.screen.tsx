import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DATE_LABEL, ROWS } from "./sample.js";
import { TodayScreen, type TodayScreenProps } from "./TodayScreen.js";

export const screen: ScreenEntry<TodayScreenProps> = {
  id: "today/morning",
  title: "Today: morning, nothing logged yet",
  component: TodayScreen,
  props: {
    dateLabel: DATE_LABEL,
    headline: "Next: breakfast",
    sub: "Around 9:30, after the gym. Your day starts with your first log.",
    rows: ROWS.morning,
  },
};
