# 0022. Nudges ring on the phone, from a list the web app hands the Android app

- **Status:** proposed; decision 2 (the postMessage hand-over) superseded by [0025](./0025-nudge-list-from-the-server.md)
- **Date:** 2026-12-15
- **Related:** [0011](./0011-day-rules-in-shared-core.md) (day and window rules), [0010](./0010-offline-first-with-phone-made-ids.md) (offline first), the Android shell (PR #19, its own ADR)

## Context

Nudges are the "Next: nudges" milestone (DIDI-1325). Didi settled their behaviour on the nudges design canvas (2026-12-15):

- **Morning:** one nudge at 9:30 if nothing is logged yet.
- **After each log:** a nudge at +3 h, a follow-up at +4 h, then a firmer long-gap nudge every hour from +5 h.
- **Snooze:** In 30 min works once per nudge, and never holds back the next nudge.
- **Buttons:** Log food and In 30 min. From 9:30 pm, Going to bed replaces In 30 min.
- **End of day:** nothing after the day closes. Swiping a nudge away counts as ignoring it.
- **One notification at a time:** each nudge replaces the last.

A web app can't schedule notifications on the phone. Web push from a server only arrives once the phone is online again. Didi wants to be nudged during long stretches offline too (2026-12-15), so nudges ship with the Android app (the TWA shell) and are scheduled on the phone.

## Decision

1. **The rules stay in TypeScript, in `src/core/nudges.ts` (pure, tested).**
   - `daySchedule` lists every nudge still to come today, with its time, words and buttons, plus tomorrow's 9:30 morning nudge.
   - `planNudges` tells Today when the next nudge comes.
   - The Android app never computes a nudge itself. It only rings the list it was given, so the rules exist once.
2. **The web app hands the list over after anything that changes it.** That means after a log is saved (offline too), when the day closes, and when the app opens. It sends `{ type: "ankr.nudges", version: 1, nudges, tomorrowMorning }` as JSON text (Chrome hands page messages to the app as strings) over the TWA postMessage channel (androidx.browser 1.6+ and Chrome 115+).
   - The Android app opens the channel. The page gets a `message` event carrying a port, checks its origin, and posts on that port. The app posts as the site's own origin, which `use_as_origin` vouches for; Chrome refused `android-app://build.didi.ankr` on Didi's phone (2026-12-16), so the page accepts both.
   - The page keeps its last list, so a port that opens after a log still gets it.
   - `assetlinks.json` lists the `delegate_permission/common.use_as_origin` relation for the app.
   - In a plain browser, or the PWA, no port opens, so nothing is sent.
   - Each nudge id is stable for its day, for example `2026-12-15:window:<entry id>`. A list that is sent again changes nothing and doesn't ring twice.
3. **The Android app rings them.**
   - Each new list replaces every alarm it had (`AlarmManager.setExactAndAllowWhileIdle`, with `USE_EXACT_ALARM`). Alarms are re-armed after a reboot or an app update.
   - Each nudge shows in Ankr's own high-importance channel, with one notification id, so a new nudge replaces the old one.
   - **Log food** opens `/add`. Tapping the nudge opens `/`.
   - **In 30 min** re-rings that nudge 30 minutes later without the button. The phone keeps this, so it works offline.
   - **Going to bed** opens `/?bed=<day>`. The web app closes the day there (offline, it queues like any write). A new list then follows, which cancels the rest.
   - Saving a log replaces the list, which also clears the showing nudge.
4. **No server part.** There's no cron trigger, push subscription, VAPID key or new table. Nothing about nudges leaves the phone.

## Reasons

- Nudges depend only on the last log and the clock, so a list made at log time is complete until the next log. That makes offline exact.
- One rules file avoids two copies (TypeScript and Kotlin) drifting apart.
- With nothing on the server, there's no cron, which Foreman's deploy hasn't been checked to support (ADR 0020), and no new personal data.

## Consequences

- Nudges only ring on the Android phone with the app installed. A browser or iPhone gets none. That is fine for one Android user, and web push could be added later for other devices.
- The list is only as fresh as the last time Ankr ran. A log made on another device reaches this phone's list the next time the app opens here.
- The channel exists only while Ankr is open in the Android app. A log made in plain Chrome reaches the alarms the next time Ankr opens in the app. That is accepted for v1.
- The full-screen alarm style and its own vibration, Didi's earlier ask, can come later in the same Android code without changing the rules.
