import type { GalleryEntry } from "../../gallery/lib/types.js";
import { TrendSummary } from "./TrendSummary.js";

export const trendSummaryGallery: GalleryEntry = {
  id: "trend-summary",
  title: "TrendSummary",
  component: TrendSummary as GalleryEntry["component"],
  variants: [
    {
      name: "Week",
      props: {
        averageGap: "3h 50m",
        rhythmNote: "Your rhythm is 3 to 4 h.",
        firstLog: { time: "9:50", period: "am" },
        lastLog: { time: "8:40", period: "pm" },
        logsPerDay: "~4",
        dailyCounts: [4, 3, 5, 3, 4, 4, 2],
      },
    },
  ],
};
