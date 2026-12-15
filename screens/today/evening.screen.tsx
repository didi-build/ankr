import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DATE_LABEL, ROWS } from "./sample.js";
import { TodayScreen, type TodayScreenProps } from "./TodayScreen.js";

export const screen: ScreenEntry<TodayScreenProps> = {
  id: "today/evening",
  title: "Today: evening, Going to bed offered",
  component: TodayScreen,
  props: {
    dateLabel: DATE_LABEL,
    headline: "Winding down",
    sub: "A small snack is welcome, or call it a day.",
    showBed: true,
    rows: ROWS.evening,
  },
};
