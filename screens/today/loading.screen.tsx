import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DATE_LABEL } from "./sample.js";
import { TodayScreen, type TodayScreenProps } from "./TodayScreen.js";

export const screen: ScreenEntry<TodayScreenProps> = {
  id: "today/loading",
  title: "Today: the day's data on its way (placeholder)",
  component: TodayScreen,
  props: { dateLabel: DATE_LABEL, headline: "", rows: [], loading: true },
};
