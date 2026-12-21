# 0032. My rhythm is the day as a timeline: a day strip, a wake time per day, and each stop's own alert

- **Status:** proposed
- **Date:** 2026-12-21
- **Related:** [0027](./0027-nudge-settings-and-account-sheet.md) (the nudge settings and channels), [0031](./0031-wake-alarm-and-time-commitments.md) (the wake alarm and commitments)

## Context

Once the wake alarm and commitments landed (ADR 0031), My rhythm opened with them, and the food nudge channels (Notifications, Alarms) sat in sections of their own below. Didi locked a new layout on 2026-12-21 (canvas "My rhythm layout options", row 2; spec `settings-design/my-rhythm-timeline-spec.md` in the project files):

- The page shows **the day as a timeline**: wake up, get ready, the commitment, first meal, food nudges, going to bed, nudges stop. A tap on a stop opens its page.
- **A day strip** (Monday to Sunday) above it picks the day. Days differ in more than weekday and weekend: each shows its wake time and a dot when a commitment is on it, and "Copy to other days" copies the shown day's wake time.
- **Each stop picks how it reaches you** on its own page: Alarm, Notification or Quiet, its sound and vibration. No separate Alarms or Notifications page.
- One **"Pause all alerts"** switch for a break, keeping the plan.

## Decision

1. **The routines blob gains fields, read leniently** (no migration, ADR 0031 decision 2): `wake.byDay` (seven entries, Monday first, each a minute of the day or null for the usual `wake.minutes`), `wake.style` and each commitment's `style` (`alarm` | `notification` | `quiet`), `wake.vibrate` and each commitment's `vibrate`, and `paused`. `PUT /api/routines` accepts them as optional, so an app from before this still saves (its routines take the defaults: usual time every day, alarm, vibrate, not paused). The rules (`wakeMinutesOn`, `rings`) are in `src/core/routines.ts` and the Dart twin, checked through `core-cases.json`.
2. **The alarm plan follows them** (`routine_plan.dart`): each day's wake alarm at that day's time; a quiet stop and everything while paused leave the plan (they still show on Today); each alarm carries `style` and `vibrate` for the phone. A test alarm rings as its commitment would, and as an alarm when the commitment is quiet.
3. **Pause stops food nudges on the server**: `GET /api/nudges` sends no nudges while `paused`, like Nudges off, without changing the food settings, so turning the pause off brings everything back as it was.
4. **Food nudges keep their settings in `alert_settings`** (ADR 0027): their page's Alarm / Notification / Quiet sets the existing channels (Alarm = alarms on; Notification = alarms off, notifications on; Quiet = both off), so the server and the phone's nudge alarms need no change.
5. **Notification style on the phone**: the alarm posts its notification in the bar with no full screen or banner, plays its sound once and vibrates once (when on), and opens the alarm's screen on a tap; an alarm-style stop rings as before. Vibrate off skips vibration for either style.
6. **Commitments not on the shown day** are listed under it ("Not on Tuesdays"), each opening its page, so one on no days (the default gym) can still be found and edited. "+ Add to this day" adds a commitment on the shown day only.
7. **Before the routines are known** (first open, offline), the timeline shows the food stops only, so the nudge settings stay reachable; the day strip, wake up and commitments wait for the routines.
8. **Missing permissions show on the main page** (Didi, 2026-12-21: an app update resets them, and granting them one stop page at a time was a chore). An "Android needs" section above the day strip lists each permission a ringing stop needs, on any day, with its own Grant button (`missingPermissions` in `rhythm_day.dart`). The stop pages keep their own lines too.

## Consequences

- Export carries the new fields with the routines.
- An app older than this build ignores `style`, `vibrate` and `paused` in the plan; the server's pause still stops its food nudges.
