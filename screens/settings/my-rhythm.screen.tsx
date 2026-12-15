import type { ScreenEntry } from "../../gallery/lib/types.js";
import { SettingsScreen, type SettingsScreenProps } from "./SettingsScreen.js";

export const screen: ScreenEntry<SettingsScreenProps> = {
  id: "settings/my-rhythm",
  title: "Settings: my rhythm",
  component: SettingsScreen,
  props: {
    gym: "8:30 to 9:30",
    firstMeal: "around 9:30",
    windowOpens: "3 h",
    windowCloses: "4 h",
    gentleAim: "3 meals, 2 snacks",
    nudges: true,
    bedOfferAfter: "9 pm",
    stopNudgesAt: "12:00 am",
    newDayAt: "5:00 am",
  },
};
