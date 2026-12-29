# 0050. The next one can be at another time, just once

- **Status:** proposed
- **Date:** 2026-12-29
- **Related:** [0049](./0049-skip-the-next-one.md) (skipping it), [0031](./0031-wake-alarm-and-time-commitments.md) (alarms), [0032](./0032-my-rhythm-day-timeline.md) (a wake time per weekday), [0043](./0043-just-once.md) (what is just once)

## Context

Skipping the next one (ADR 0049) left out the other one-time change. Didi asked for it: "a one-time change, either to cancel, which has already been implemented, or a one-time change to change the time of it", with the week after as normal (2026-12-29). The details below are assumptions Didi hasn't confirmed.

## Decision

1. **The sheet from holding a stop has both**: "Change the time" and "Skip it", and on a day that is changed, "Bring it back" or "Back to the usual time". The stop's own page opens the same sheet.
2. **Changing the time moves the whole thing.** A commitment keeps its length, and getting ready, Head out and the alarm move with its start. The sheet says when the alarm would ring, and if that is before the wake alarm.
3. **The wake alarm and each commitment are moved on their own**, as they are skipped.
4. **The time is kept per date in `dayTimes`**, next to `offDays`, with no new table, route or migration. A date is either skipped or moved. Picking the usual time is no change, and dates gone by are dropped at the next one.
5. **`commitmentsOn` answers a commitment as it is that day** (`onDay`), so the alarm plan, Today and the list need no rule of their own.
6. **Only a time whose alarm can still ring that day is offered.** Once today's has rung, the next one is a week on; going later today is in the + button (ADR 0042).
7. **My rhythm shows it at the new time**, marked "Just once", with "Usually 8:20" under it.

## Consequences

- An app from before this rings at the usual time, and drops the change if it saves the routines.
- A commitment moved so late that it would pass midnight ends at 11:59 pm.
- A commitment moved to just after midnight can't get steps that would ring the day before, so that edit is refused until the date is put back or dropped.
