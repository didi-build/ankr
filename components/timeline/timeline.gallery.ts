import type { GalleryEntry } from "../../gallery/lib/types.js";
import { Timeline, type TimelineRow } from "./Timeline.js";

const breakfast: TimelineRow = {
  kind: "entry",
  id: "e1",
  time: "9:40",
  name: "Breakfast",
  note: "After the gym. Really hungry.",
  photos: [{ tone: 1 }],
};
const lunch: TimelineRow = {
  kind: "entry",
  id: "e2",
  time: "12:10",
  name: "Lunch",
  note: "Food came out in rounds.",
  photos: [{ tone: 2 }, { tone: 3 }, { tone: 1 }],
};

export const timelineGallery: GalleryEntry = {
  id: "timeline",
  title: "Timeline",
  component: Timeline as GalleryEntry["component"],
  variants: [
    {
      name: "Between meals",
      props: {
        rows: [
          breakfast,
          { kind: "gap", minutes: 150, label: "2h 30m" },
          lunch,
          { kind: "live", minutes: 132, label: "2h 12m so far" },
          {
            kind: "next",
            time: "~3:10",
            name: "Afternoon snack",
            note: "around 3:10 to 4:10",
            open: false,
          },
          { kind: "later", time: "~7:00", name: "Dinner" },
        ],
      },
    },
    {
      name: "Window open",
      props: {
        rows: [
          lunch,
          { kind: "live", minutes: 185, label: "3h 5m so far" },
          {
            kind: "next",
            time: "Now",
            name: "Afternoon snack",
            note: "whenever you’re ready",
            open: true,
          },
        ],
      },
    },
    {
      name: "Day closed",
      props: {
        rows: [
          lunch,
          { kind: "gap", minutes: 260, label: "4h 20m" },
          { kind: "mark", time: "11:40", label: "Bed" },
        ],
      },
    },
  ],
};
