import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DATE_LABEL, ROWS, pagerEntries } from "./sample.js";
import { TodayScreen, type TodayScreenProps } from "./TodayScreen.js";

export const screen: ScreenEntry<TodayScreenProps> = {
  id: "today/entry-open",
  title: "Today: an entry opened in the pager",
  component: TodayScreen,
  props: {
    dateLabel: DATE_LABEL,
    headline: "Next: snack",
    countdown: { value: "48 min", around: "3:10" },
    rows: ROWS.betweenMeals,
    pager: { entries: pagerEntries(ROWS.betweenMeals, DATE_LABEL), startIndex: 1 },
  },
};
