import type { ScreenEntry } from "../../gallery/lib/types.js";
import { AddScreen, type AddScreenProps } from "./AddScreen.js";

export const screen: ScreenEntry<AddScreenProps> = {
  id: "add/viewfinder",
  title: "Add: viewfinder (opened from the shortcut)",
  component: AddScreen,
  props: {
    step: "viewfinder",
    time: "3:12",
    period: "pm",
    dateLabel: "Monday, Dec 14",
  },
};
