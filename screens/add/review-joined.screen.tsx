import type { ScreenEntry } from "../../gallery/lib/types.js";
import { AddScreen, type AddScreenProps } from "./AddScreen.js";

export const screen: ScreenEntry<AddScreenProps> = {
  id: "add/review-joined",
  title: "Add: review, part of the 12:10 lunch",
  component: AddScreen,
  props: {
    step: "review",
    review: {
      stamp: "3:12 pm",
      name: "Lunch",
      recent: { time: "12:10", name: "Lunch", joined: true },
      photos: [
        { tone: 2, tag: "12:10", earlier: true },
        { tone: 3, tag: "12:10", earlier: true },
        { tone: 1, tag: "12:10", earlier: true },
        { tone: 2, tag: "NEW" },
      ],
      note: "Food came out in rounds.",
    },
  },
};
