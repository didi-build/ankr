import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DATE_LABEL, ROWS } from "./sample.js";
import { TodayScreen, type TodayScreenProps } from "./TodayScreen.js";

export const screen: ScreenEntry<TodayScreenProps> = {
  id: "today/between-meals",
  title: "Today: between meals, counting down",
  component: TodayScreen,
  props: {
    dateLabel: DATE_LABEL,
    headline: "Next: snack",
    countdown: { value: "48 min", around: "3:10" },
    rows: ROWS.betweenMeals,
  },
};
