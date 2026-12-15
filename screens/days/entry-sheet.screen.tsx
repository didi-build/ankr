import type { ScreenEntry } from "../../gallery/lib/types.js";
import { DaysScreen, type DaysScreenProps } from "./DaysScreen.js";
import { DAYS_SAMPLE } from "./sample.js";

export const screen: ScreenEntry<DaysScreenProps> = {
  id: "days/entry-sheet",
  title: "Days: an entry opened in the sheet",
  component: DaysScreen,
  props: {
    view: "Photos",
    ...DAYS_SAMPLE,
    sheet: {
      title: "Lunch",
      meta: "12:10 · 3 photos, countdown from the first",
      note: "Food came out in rounds, so a few photos.",
      photos: [
        { tone: 2, label: "12:10" },
        { tone: 3, label: "+12 min" },
        { tone: 1, label: "+24 min" },
      ],
    },
  },
};
