/**
 * Where a time sits on a Days track, which runs from 6 am to 2 am the next day. `hour` is hours
 * since the day's midnight, so 1:30 am the next day is 25.5. The left edge is pulled in by the
 * item's own width so items stay inside the card.
 */
export function trackLeft(hour: number, width: number): string {
  const f = Math.max(0, Math.min(1, (hour - 6) / 20));
  return `calc(${(f * 100).toFixed(1)}% - ${(width * f).toFixed(0)}px)`;
}
