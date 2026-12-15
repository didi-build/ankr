// Sample content for the Today screens: the prototype's Monday, in the product's own words.
import type { PagerEntry } from "../../components/entry-pager/EntryPager.js";
import type { TimelineRow } from "../../components/timeline/Timeline.js";

type EntryRow = Extract<TimelineRow, { kind: "entry" }>;

export const DATE_LABEL = "Monday, Dec 14";

const breakfast: EntryRow = {
  kind: "entry",
  id: "breakfast",
  time: "9:40",
  name: "Breakfast",
  note: "After the gym. Really hungry.",
  photos: [{ tone: 1 }],
};
const lunch: EntryRow = {
  kind: "entry",
  id: "lunch",
  time: "12:10",
  name: "Lunch",
  note: "Food came out in rounds.",
  photos: [{ tone: 2 }, { tone: 3 }, { tone: 1 }],
};
const snack: EntryRow = {
  kind: "entry",
  id: "snack",
  time: "4:10",
  name: "Afternoon snack",
  note: "Apple and almonds",
  photos: [{ tone: 3 }],
};
const dinner: EntryRow = {
  kind: "entry",
  id: "dinner",
  time: "7:20",
  name: "Dinner",
  note: "Out with a friend, nice and slow.",
  photos: [{ tone: 1 }, { tone: 2 }],
};

const morningToLunch: TimelineRow[] = [
  breakfast,
  { kind: "gap", minutes: 150, label: "2h 30m" },
  lunch,
];
const lunchToDinner: TimelineRow[] = [
  lunch,
  { kind: "gap", minutes: 240, label: "4h" },
  snack,
  { kind: "gap", minutes: 190, label: "3h 10m" },
  dinner,
];

export const ROWS = {
  morning: [
    {
      kind: "next",
      time: "~9:30",
      name: "Breakfast",
      note: "first nudge at 9:30",
      open: false,
    },
    { kind: "later", time: "~12:30", name: "Lunch" },
    { kind: "later", time: "~3:30", name: "Afternoon snack" },
    { kind: "later", time: "~7:00", name: "Dinner" },
  ],
  betweenMeals: [
    ...morningToLunch,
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
  timeToEat: [
    ...morningToLunch,
    { kind: "live", minutes: 185, label: "3h 5m so far" },
    {
      kind: "next",
      time: "Now",
      name: "Afternoon snack",
      note: "whenever you’re ready",
      open: true,
    },
    { kind: "later", time: "~7:00", name: "Dinner" },
  ],
  evening: [...lunchToDinner, { kind: "live", minutes: 110, label: "1h 50m so far" }],
  closed: [
    ...lunchToDinner,
    { kind: "gap", minutes: 260, label: "4h 20m" },
    { kind: "mark", time: "11:40", label: "Bed" },
  ],
} satisfies Record<string, TimelineRow[]>;

/** The pager's pages for a timeline: its entries, each with the gap after the one before. */
export function pagerEntries(rows: TimelineRow[], dateLabel: string): PagerEntry[] {
  const pages: PagerEntry[] = [];
  let prevEntry: EntryRow | undefined;
  rows.forEach((row, i) => {
    if (row.kind !== "entry") return;
    const before = rows[i - 1];
    pages.push({
      id: row.id,
      time: row.time,
      dateLabel,
      name: row.name,
      note: row.note,
      photos: row.photos,
      gapLabel:
        before?.kind === "gap" && prevEntry
          ? `${before.label} after ${prevEntry.name.toLowerCase()}`
          : undefined,
    });
    prevEntry = row;
  });
  return pages;
}
