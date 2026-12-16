# 0023. Keep Today and Days mounted, share one read cache, and draw placeholders first

- **Status:** accepted
- **Date:** 2026-12-16
- **Related:** [0010](./0010-offline-first-with-phone-made-ids.md), [0014](./0014-cache-app-shell-and-hashed-assets.md)

## Context

On the phone (Didi, 2026-12-16) opening the app, swiping to Days and swiping back each took "a beat" before anything drew, and then the whole page appeared at once. The cause was in how the app loaded and mounted pages:

1. **Every page asked the server again on every mount.** `useLoad` started each page in `loading` with no memory of earlier answers. The swipe's incoming page mounted fresh, and the page left behind unmounted, so every swipe back asked again.
2. **A loading page drew nothing.** Today drew an empty headline and no rows; Days drew no strips. Then the data arrived and the whole page appeared, with its entrance animations playing again.
3. **Opening waited for two round trips in a row.** The shell waited for `GET /api/settings` before drawing any page, and only then did Today ask for its day.
4. **The landing swipe moved the page's DOM node.** The shell drew the leaving, peeking and current pages as separate children, so a page changing role moved in the DOM, which can lose its scroll and replay its animations.

## Decision

1. **One read cache, shared by every page** (`src/app/data-cache.ts`). Each read has a key (`src/app/queries.ts`). A page shows what is known on its first frame and refreshes behind it (stale-while-revalidate). Requests for the same key share one request. Answers younger than 30 seconds are not asked again when a page mounts. An answer equal to the one held keeps the same object, so nothing re-renders. After any write (a new log, Going to bed) every entry is marked stale, and the pages on screen refresh. Coming back to the app marks everything stale too, as before. Memory only, one cache per sign-in.
2. **Today and Days stay mounted once shown** (`src/app/stage.ts`). The one out of view is hidden with `visibility: hidden`, not unmounted and not `display: none`, so it keeps its data, scroll and finished animations. Shortly after opening, the other one is prepared hidden, so the first swipe finds it drawn. Add (camera) and Settings still mount only while in view. Pages are drawn in one fixed order whatever their roles, so React never moves a page's DOM node. Only the page in view may hide the nav.
3. **Placeholders first.** While Today's day or Days' list has never loaded, the screens draw the shapes of what is coming (`loading` on `TodayScreen` and `DaysScreen`, the `r-skel` class in Rhythm): grey blocks only, no text or colour, breathing softly, still under reduced motion. Today keeps its real date; Days keeps its real header. The data then replaces the shapes in place.
4. **Open without waiting for the settings.** The shell asks for Today's and Days' data at once, in parallel with `GET /api/settings`. The day cutoff from the last settings answer is kept in `localStorage` (`src/app/remembered-cutoff.ts`), so a phone that has opened Ankr signed in before draws Today straight away. It is forgotten on sign-out, account delete and any 401, so a signed-out phone still waits for the settings answer, which decides landing or sign-in.

## Reasons

- Most of the "beat" was the network and remounting. Caching and keeping pages mounted remove both for every swipe after the first open.
- Stale-while-revalidate keeps the view honest: a log from another device still shows up when the app comes back or the data is older than 30 seconds.
- A tiny in-house cache (about 150 lines, unit-tested) is enough for two reads and avoids a dependency. ADR 0010's offline reads can later keep these same answers on the phone behind the same class.
- The cutoff is a setting (minutes after midnight), not personal data, so keeping it on the phone does not change the data map.

## Consequences

- A write must call the `reload` that `useLoad` returns (Add and Going to bed do), or the pages keep showing the old data until the app comes back.
- Two pages stay in memory. Both are small; Add, with the camera, is never kept.
- The placeholder is a new state of the Today and Days screens. It adds gallery screens `today/loading` and `days/loading` and does not change how the approved screens draw.
- A fresh open on a new phone still waits for one settings answer, and the first open of the day still waits for one data answer, behind the placeholders.
