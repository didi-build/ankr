// Sample content for the Days screens: the prototype's last four days and week.
import type { DayLog } from "../../components/day-strip/DayStrip.js";
import type { Photo } from "../../components/photo-stack/photo.js";
import type { DaysScreenProps } from "./DaysScreen.js";

const TONES: Photo["tone"][] = [1, 2, 3];

function logs(list: [number, string, string, number?][], seed: number): DayLog[] {
  return list.map(([hour, time, name, count = 1], i) => ({
    id: `${seed}-${i}`,
    hour,
    time,
    name,
    photos: Array.from({ length: count }, (_, k) => ({
      tone: TONES[(i + seed + k) % 3],
    })),
  }));
}

export const DAYS_SAMPLE: Omit<DaysScreenProps, "view"> = {
  days: [
    {
      label: "Today",
      meta: "9:40 am · so far",
      gaps: "Gap: 2h 30m",
      logs: logs(
        [
          [9.67, "9:40", "Breakfast"],
          [12.17, "12:10", "Lunch", 3],
        ],
        0,
      ),
    },
    {
      label: "Sunday",
      meta: "10:30 am to 12:50 am",
      gaps: "Gaps: 3h 45m · 6h 25m · 4h 10m",
      logs: logs(
        [
          [10.5, "10:30", "Breakfast"],
          [14.25, "2:15", "Lunch"],
          [20.67, "8:40", "Dinner", 2],
          [24.83, "12:50", "Late snack"],
        ],
        1,
      ),
    },
    {
      label: "Saturday",
      meta: "9:50 am to 7:45 pm",
      gaps: "Gaps: 3h 20m · 3h 20m · 3h 15m",
      logs: logs(
        [
          [9.83, "9:50", "Breakfast"],
          [13.17, "1:10", "Lunch"],
          [16.5, "4:30", "Afternoon snack"],
          [19.75, "7:45", "Dinner"],
        ],
        2,
      ),
    },
    {
      label: "Friday",
      meta: "9:35 am to 7:30 pm",
      gaps: "Gaps: 3h 15m · 6h 40m",
      logs: logs(
        [
          [9.58, "9:35", "Breakfast"],
          [12.83, "12:50", "Lunch"],
          [19.5, "7:30", "Dinner", 2],
        ],
        0,
      ),
    },
  ],
  week: [
    { day: "Tue", hours: [9.6, 13, 16.4, 19.5] },
    { day: "Wed", hours: [9.9, 13.2, 19.1] },
    { day: "Thu", hours: [9.5, 12.8, 16, 19.4, 21.5] },
    { day: "Fri", hours: [9.6, 12.8, 19.5] },
    { day: "Sat", hours: [9.8, 13.2, 16.5, 19.7] },
    { day: "Sun", hours: [10.5, 14.2, 20.7, 24.8] },
    { day: "Mon", hours: [9.7, 12.2] },
  ],
  summary: {
    averageGap: "3h 50m",
    rhythmNote: "Your rhythm is 3 to 4 h.",
    firstLog: { time: "9:50", period: "am" },
    lastLog: { time: "8:40", period: "pm" },
    logsPerDay: "~4",
    dailyCounts: [4, 3, 5, 3, 4, 4, 2],
  },
};
