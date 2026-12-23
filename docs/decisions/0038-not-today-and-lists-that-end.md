# 0038. "Not today" at any point, and an unfinished list ends with its commitment

- **Status:** proposed
- **Date:** 2026-12-23
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (the checklist, "No gym today")

## Context

Didi didn't make it to the gym, found no way to say so, and the list stayed on the phone (2026-12-23). "No gym today" existed, but only as a swipe on the last row, "I'm at the gym". A checklist that was started had no end unless it was answered.

## Decision

1. **"Not today" is always in reach.** It is a quiet word under the progress bar in the app, at the foot of the floating card, and a button on the alarm's notifications. It ends the checklist whatever is left on it. What was ticked stays ticked. The day is kept as `skipped`, the same as the swipe, so nothing new is stored.
2. **One tap, then Undo.** There is no question first. "No gym today." shows for a few seconds with Undo, which carries on where the list was.
3. **An unfinished list ends when its commitment does** (the gym's 9:30). It leaves the floating card, the widget, Today's headline and the notifications. This also covers an alarm that was never started.
4. **Ending by itself claims nothing.** Nobody said whether Didi went, so the day isn't marked skipped or missed. Today shows what was ticked, and Looking back keeps its "not checked in".
5. **The phone decides** (`CommitmentRun.endIfOver`). A timer does it, and so does every read of the checklist, since Android may run the timer late. Arming runs after an update, so a list already stuck closes then.

## Consequences

- Once it has ended by itself, a late arrival can't be recorded.
- Today works the end out from the plan's end time, since the stored run has no field for it.
- The full-screen alarm and the banner keep their locked look, without "Not today". Their notification has it.
