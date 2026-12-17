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
    {
      name: "First log",
      props: {
        label: "Today",
        meta: "9:30 am · so far",
        gaps: "First log of the day",
        logs: [
          {
            id: "a",
            hour: 9.5,
            time: "9:30",
            name: "Breakfast",
            photos: [{ tone: 1 }],
          },
        ],
      },
    },
    {
      name: "Close together",
      props: {
        label: "Snack streak",
        meta: "12:10 pm to 3:30 pm",
        gaps: "Gaps: 1h 55m · 45 min · 40 min",
        logs: [
          { id: "a", hour: 12.17, time: "12:10", name: "Lunch", photos: [{ tone: 2 }] },
          { id: "b", hour: 14.08, time: "2:05", name: "Snack", photos: [{ tone: 3 }] },
          {
            id: "c",
            hour: 14.83,
            time: "2:50",
            name: "Snack",
            photos: [{ tone: 1 }, { tone: 2 }],
          },
          { id: "d", hour: 15.5, time: "3:30", name: "Snack", photos: [{ tone: 3 }] },
        ],
      },
    },
  ],
};
