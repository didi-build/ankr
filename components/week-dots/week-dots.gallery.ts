import type { GalleryEntry } from "../../gallery/lib/types.js";
import { WeekDots } from "./WeekDots.js";

export const weekDotsGallery: GalleryEntry = {
  id: "week-dots",
  title: "WeekDots",
  component: WeekDots as GalleryEntry["component"],
  variants: [
    {
      name: "Week",
      props: {
        days: [
          { day: "Sat", hours: [9.8, 13.2, 16.5, 19.7] },
          { day: "Sun", hours: [10.5, 14.2, 20.7, 24.8] },
          { day: "Mon", hours: [9.7, 12.2] },
        ],
      },
    },
  ],
};
