# 0049. The next one can be skipped, and the week after it is back

- **Status:** proposed
- **Date:** 2026-12-28
- **Related:** [0050](./0050-move-the-next-one.md) (the sheet also changes the time), [0031](./0031-wake-alarm-and-time-commitments.md) (alarms), [0032](./0032-my-rhythm-day-timeline.md) (My rhythm as a day), [0038](./0038-not-today-and-lists-that-end.md) (Not today), [0041](./0041-my-rhythm-deletes-the-same-way.md) (the Undo bar), [0043](./0043-just-once.md) (what is just once can take a gym off its day)

## Context

To miss one gym, Didi had to take it off the day in My rhythm and remember to put it back. They asked for "skip next one, auto resumes the following week" for each day of the week, "maybe if I hold press one of the list items" (2026-12-28). The details below are assumptions Didi hasn't confirmed.

## Decision

1. **Holding a stop on the day opens a sheet that skips it on that date.** It names the date, when it is back and what else still rings that morning, with one button. Since a hold can't be seen, a line under the day strip says so, and the stop's own page has the same button.
2. **The wake alarm and each commitment are skipped on their own.** Getting ready and Head out belong to their commitment, so holding them skips that.
3. **Food can't be skipped.** First meal and Food nudges are the anchor of the day, and "Pause all alerts" is there for a break.
4. **A skip is a date in `offDays`**, on the wake alarm or the commitment, saved with the other routines: no new table, route or migration. Nothing has to run for it to come back, since no other date is touched. Dates gone by are dropped at the next skip.
5. **Once today's has rung, the next one is a week on.** Today's stop then says "Next one skipped, Jan 4". Until it rings, today's own can be skipped.
6. **A skipped stop stays on its day in My rhythm, crossed out**, with the day it is back. Holding it again brings it back, and so does Undo right after. Today and Looking back don't show it, as with any day it isn't on.
7. **A wake time that something just once asked for still rings** on a day the usual alarm is skipped. That day's wake alarm is changed where it was set.

## Consequences

- An app from before this ignores the skip, and drops it if it saves the routines.
- Trends doesn't count a skipped day, since nothing rang.
- One date at a time: for a longer break, skip each, or pause all alerts.
