import type { ScreenEntry } from "../../gallery/lib/types.js";
import { OfflineScreen, type OfflineScreenProps } from "./OfflineScreen.js";

export const screen: ScreenEntry<OfflineScreenProps> = {
  id: "offline/saved-on-phone",
  title: "Offline: logs saved on the phone",
  component: OfflineScreen,
  props: {
    summary: "Your 2 newest logs are on this phone and will sync on their own.",
    toast: "Saved on your phone. It’ll sync later.",
    logs: [
      {
        id: "snack",
        time: "3:55",
        name: "Afternoon snack",
        note: "Apple and almonds on the bus",
        photos: [{ tone: 3 }],
        onPhone: true,
        gapBelow: { minutes: 195, label: "3h 15m" },
      },
      {
        id: "lunch",
        time: "12:40",
        name: "Lunch",
        note: "No note",
        photos: [{ tone: 2 }],
        onPhone: true,
        gapBelow: { minutes: 180, label: "3h" },
      },
      {
        id: "breakfast",
        time: "9:40",
        name: "Breakfast",
        note: "After the gym",
        photos: [{ tone: 1 }],
        onPhone: false,
      },
    ],
  },
};
