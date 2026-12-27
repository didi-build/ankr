# 0045. A running list is a header over the app, and food is always one tap away

- **Status:** proposed
- **Date:** 2026-12-27
- **Related:** [0030](./0030-home-screen-widget.md) (widget), [0031](./0031-wake-alarm-and-time-commitments.md) (the list, its floating card and its widget), [0038](./0038-not-today-and-lists-that-end.md) (Not today), [0043](./0043-just-once.md) (Just once)

## Context

On the first real day with a plan set the night before, needing to eat got in the way of finishing it, and logging it was hard (Didi, 2026-12-26). The open list covered the whole app, with only Android's back to leave it. Log food from a nudge or the icon opened **under** the list. The widget dropped Log food while a list ran. Didi approved a prototype where the list is a small header on every screen, "similar to the banner", rather than a camera of its own over the list.

## Decision

1. **While a list runs, every screen has it as a small header:** minutes left, what they count, the current step, an arrow. Setup pages and sheets have it too. It is drawn above the app's navigator, which makes room for it.
2. **A tap opens the full list.** Swiped right the step is done, left it is skipped, like the list's band. A step with small items open is finished on the full list, which shows them. "Not today" stays only on the full list (ADR 0038).
3. **The full list shrinks into the header** by an arrow beside the dots, by Back, and by asking for another page. A link to a page also closes setup pages and sheets, so nothing opens underneath.
4. **"Log food" is on the full list and the floating card**, and opens the usual Add page. Saving ends on Today, the header still there.
5. **The list floats over other apps whenever it runs** and Ankr leaves the screen, not only when it was open in full. It doesn't float over the photo picker or camera app that Add opened.
6. **The widget's water is Log food at every size, while a list runs too;** the white part opens the list. To make room, the 2×2 loses its "GETTING READY" line, the 2×1 its pace in words (red still says behind), and the 1×1 its done bar, with deeper water to tap.
7. **The phone says which list runs** (`readyNow`), so the header is right after a cold start and after steps taken on the floating card.

## Reasons

- One header is less to learn than a second camera screen, and it helps with everything else done during a list, not only food.
- The list, header, floating card and widget all read the one list the phone keeps (ADR 0031), so none can disagree.
- Same places, same meaning: water logs food, always.

## Consequences

- A list left behind shows on every screen until it is finished, let go of with "Not today", or over.
- Opening the list, or a link, from a half-filled setup page drops what was filled in.
- The full list and the header share one swipe (`swipe_band.dart`).
- Where eating itself fits in the plan is a decision of its own, to follow.
