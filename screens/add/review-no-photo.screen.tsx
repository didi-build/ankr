import type { ScreenEntry } from "../../gallery/lib/types.js";
import { AddScreen, type AddScreenProps } from "./AddScreen.js";

export const screen: ScreenEntry<AddScreenProps> = {
  id: "add/review-no-photo",
  title: "Add: review, logged with No photo",
  component: AddScreen,
  props: {
    step: "review",
    review: {
      stamp: "5:52 pm",
      timeValue: "17:52",
      name: "Dinner",
      photos: [],
      note: "",
    },
  },
};
