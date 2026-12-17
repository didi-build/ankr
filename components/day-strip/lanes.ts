/**
 * Where each log goes on a Days strip (Looking back > Photos). The strip's line runs 6 am to
 * 2 am the next day, and every log keeps a dot at its true time on that line. The photo and time
 * sit above the line for the 1st, 3rd, 5th... log and below it for the 2nd, 4th..., so close
 * neighbours never share a spot. Within one side, photos keep at least `minGap` px apart: when a
 * photo has to slide over, its stem leans back to its dot.
 */

export type Lane = "above" | "below";

export type LogPlace = {
  lane: Lane;
  /** Centre of the dot on the line, in px from the strip's left edge. */
  dotX: number;
  /** Centre of the photo and its time, in px from the strip's left edge. */
  itemX: number;
};

/** Width of a photo stack plus room for its count badge. */
export const ITEM_WIDTH = 38;
/** Smallest distance between two photo centres on the same side of the line. */
export const MIN_GAP = 54;
/** Dot size; dots sit this far in from the strip's edges at 6 am and 2 am. */
const DOT = 10;

/** Where a time sits on the line: 6 am at the left edge, 2 am the next day at the right. */
export function dotX(hour: number, width: number): number {
  const f = Math.max(0, Math.min(1, (hour - 6) / 20));
  return DOT / 2 + f * (width - DOT);
}

/** Spreads one side's photos so each is at least `gap` from the next and all stay inside. */
function spread(wanted: number[], width: number, gap: number): number[] {
  const lo = ITEM_WIDTH / 2;
  const hi = width - ITEM_WIDTH / 2;
  const out: number[] = [];
  for (const x of wanted) {
    const prev = out.at(-1);
    out.push(prev === undefined ? Math.max(lo, x) : Math.max(x, prev + gap));
  }
  // Pull back from the right edge, keeping the gap, if the push ran past it.
  for (let i = out.length - 1; i >= 0; i--) {
    const limit = i === out.length - 1 ? hi : out[i + 1]! - gap;
    out[i] = Math.min(out[i]!, limit);
  }
  return out;
}

/** Places a day's logs, given their hours (in order) and the strip's width in px. */
export function placeLogs(hours: number[], width: number, gap = MIN_GAP): LogPlace[] {
  const dots = hours.map((h) => dotX(h, width));
  const places: LogPlace[] = dots.map((x, i) => ({
    lane: i % 2 === 0 ? "above" : "below",
    dotX: x,
    itemX: x,
  }));
  for (const lane of ["above", "below"] as const) {
    const idx = places.flatMap((p, i) => (p.lane === lane ? [i] : []));
    const xs = spread(
      idx.map((i) => dots[i]!),
      width,
      gap,
    );
    idx.forEach((i, k) => (places[i]!.itemX = xs[k]!));
  }
  return places;
}
