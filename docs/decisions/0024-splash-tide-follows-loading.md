# 0024. A splash drawn by the page, whose tide is the loading progress

- **Status:** accepted
- **Date:** 2026-12-17
- **Related:** [0019](./0019-sea-glass-accent-and-anchor-mark.md), [0021](./0021-android-app-as-trusted-web-activity.md), [0023](./0023-keep-pages-mounted-and-cache-reads.md)

## Context

Opening Ankr showed a brief blank screen while the app's code and fonts loaded, then Today with placeholders. Didi asked for a proper splash (2026-12-17) and picked, on the design canvas (https://claude.ai/artifact/KsX7NPgGYfKnh2dxxjPL1y, "Mix 1 · Drop and settle"), a full Sea glass screen where the anchor drops on its rope and settles, "Ankr / Anchor your day" fades in, and a tide rises from the bottom. Didi's rules for it: the exit is not timed, the rising tide **is** the loading bar; it rises smoothly, never in jerks; the anchor drops and then stays still; nothing shifts.

## Decision

1. **index.html draws the splash** (`#splash`, with its CSS inline in the page head), so it is the first frame on Android, the installed web app and the browser, before any script has arrived. Its word font (Hanken Grotesk 800) is preloaded and blocks rather than swaps, so the words never change shape.
2. **The tide is the warm ground rising and uncovering the first screen underneath.** One CSS variable, `--tide` (0 to 1), moves the Sea glass up while its contents move back down by the same amount, so the anchor and words stay exactly where they are as the waterline passes them. When the tide reaches the top, the splash is removed and the screen is already in place: there is no separate exit.
3. **Progress comes from real steps** (`src/app/splash.ts`): the page has drawn (CSS creeps the tide to 0.2, through a registered `@property`), the app's code runs (0.35), the fonts are ready (0.55), and the first screen has what it needs (top). Today and Days report ready when their data has arrived or failed; other screens report at once (`useSplashReady`). Between steps the goal keeps creeping toward 0.88, so the tide never stops, and the tide follows its goal with a critically damped follow, so it never jumps or goes back down. It holds still until the anchor has landed (650 ms after the page started).
4. **It always ends.** After 8 s it stops waiting (offline, a hung request) and finishes the tide; the screen then shows its own placeholders or offline message.
5. **Reduce Motion:** nothing moves; the splash fades out in 200 ms once ready.
6. **The phone's own launch screen matches.** The manifest's `background_color` is Sea glass, and the page starts the status bar Sea glass, switching to the warm ground when the splash is gone. The Android app's native launch window is styled in the Android app's own change.

## Reasons

- Drawing the splash in the page, not in React, is the only way it can be the first frame; the bundle and fonts are exactly what it waits for.
- A tide driven by real steps answers Didi's "the tide is the loading bar"; the follow keeps it smooth even though the steps arrive in jumps.
- Moving only `transform` (and opacity under reduced motion) keeps it on the compositor (design rules: transform/opacity only).

## Consequences

- Every cold open shows the splash for at least the anchor's landing plus the last stretch of tide, about 0.9 s, even when everything is cached. Opens inside the app (page changes) never show it.
- The landing page and `/privacy` show it too, before their own content.
- A first screen added later must call `useSplashReady`, or the splash waits for the 8 s give-up.
- If Today is still loading when the parked Days page reports ready, the splash can leave onto Today's placeholders (ADR 0023), which is what they are for.
