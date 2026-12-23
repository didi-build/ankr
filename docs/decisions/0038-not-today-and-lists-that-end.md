# 0038. "Not today", lists that end, and days that show only what happened

- **Status:** proposed
- **Date:** 2026-12-23
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (the checklist, "No gym today")

## Context

Didi didn't make it to the gym, found no way to say so, and the list stayed on the phone (2026-12-23). "No gym today" existed, but only as a swipe on the last row, "I'm at the gym". A checklist that was started had no end unless it was answered.

## Decision

1. **"Not today" is out of the way, in the app's full-screen list only.** Three dots at the top open a sheet, and "Not today" is a button there. It always takes at least two taps. Didi tried a prototype with it in plain sight on the list, the floating card and the notifications, and asked for this instead (2026-12-23). The floating card's arrival row no longer swipes left to say no gym. The full-screen list's still does.
2. **It ends the list, with Undo.** "No gym today." shows for a few seconds, and Undo carries on where the list was. The run is kept as `skipped`, as before, so nothing new is stored.
3. **An unfinished list ends when its commitment does** (the gym's 9:30). It leaves the floating card, the widget and the notifications. This also covers an alarm that was never started. Ending by itself doesn't mark the run skipped, since nobody said.
4. **A commitment that didn't happen isn't shown on its day.** With no arrival, Today drops it and its get-ready list as soon as "Not today" is said, or once its time is over. Looking back's week never shows it. Didi wants a day to show at a glance what it consisted of. Tasks ticked before giving up go from view with it, except a shared routine's ([0039](./0039-missed-commitment-keeps-its-routine.md)).
5. **The phone decides the end** (`CommitmentRun.endIfOver`). A timer does it, and so does every read of the checklist, since Android may run the timer late. Arming runs after an update, so a list already stuck closes then.

## Consequences

- Someone who went but never said "I'm at the gym" sees no gym that day, and can't add the arrival later.
- The runs and their task times are still kept, and Trends still uses them.
- Today works the end out from the plan's end time, since the stored run has no field for it.
