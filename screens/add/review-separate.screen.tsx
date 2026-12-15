import type { ScreenEntry } from "../../gallery/lib/types.js";
import { AddScreen, type AddScreenProps } from "./AddScreen.js";

export const screen: ScreenEntry<AddScreenProps> = {
  id: "add/review-separate",
  title: "Add: review, a separate entry",
  component: AddScreen,
  props: {
    step: "review",
    review: {
      stamp: "3:12 pm",
      name: "Afternoon snack",
      recent: { time: "12:10", name: "Lunch", joined: false },
      photos: [{ tone: 2 }],
      note: "",
    },
  },
};
