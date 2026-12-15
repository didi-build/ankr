import type { GalleryEntry } from "../../gallery/lib/types.js";
import { DayStrip } from "./DayStrip.js";

export const dayStripGallery: GalleryEntry = {
  id: "day-strip",
  title: "DayStrip",
  component: DayStrip as GalleryEntry["component"],
  variants: [
    {
      name: "Full day",
      props: {
        label: "Sunday",
        meta: "10:30 am to 12:50 am",
        gaps: "Gaps: 3h 45m · 6h 25m · 4h 10m",
        logs: [
          {
            id: "a",
            hour: 10.5,
            time: "10:30",
            name: "Breakfast",
            photos: [{ tone: 2 }],
          },
          { id: "b", hour: 14.25, time: "2:15", name: "Lunch", photos: [{ tone: 3 }] },
          {
            id: "c",
            hour: 20.67,
            time: "8:40",
            name: "Dinner",
            photos: [{ tone: 1 }, { tone: 2 }],
          },
          {
            id: "d",
            hour: 24.83,
            time: "12:50",
            name: "Late snack",
            photos: [{ tone: 2 }],
          },
        ],
      },
    },
  ],
};
