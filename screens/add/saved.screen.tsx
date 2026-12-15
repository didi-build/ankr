import type { ScreenEntry } from "../../gallery/lib/types.js";
import { AddScreen, type AddScreenProps } from "./AddScreen.js";

export const screen: ScreenEntry<AddScreenProps> = {
  id: "add/saved",
  title: "Add: saved",
  component: AddScreen,
  props: {
    step: "saved",
    title: "Afternoon snack saved",
    next: "Next: something around 6:10 to 7:10 pm. I’ll give you a gentle nudge.",
  },
};
