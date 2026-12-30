# 0043. Something can be set just once, and its list counts down to leaving

- **Status:** proposed
- **Date:** 2026-12-25
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (alarms, runs and the checklist), [0032](./0032-my-rhythm-day-timeline.md) (My rhythm as a day), [0036](./0036-starter-routine.md) (Getting ready), [0038](./0038-not-today-and-lists-that-end.md) (Not today), [0041](./0041-my-rhythm-deletes-the-same-way.md) (one way to delete), [0042](./0042-any-time.md) (at any time, today)

## Context

Didi had to be somewhere at a set time the next day, once, and might or might not go to the gym before it (2026-12-25). A commitment could only be weekly, and "Later today" (ADR 0042) only covers today. They approved a prototype of a "just this once" option.

## Decision

1. **Something set just once is a commitment with a `date`.** Its `days` are none, so an app from before this never rings it weekly. It is saved with the other routines: no new table, route or migration. Once its day is over it no longer shows, and setting up the next one drops it.
2. **What it changes about that day is kept on it.** `skips` lists the weekly commitments that are off that day, `wakeMinutes` is the wake time that day. Deleting it, or moving it to another day, puts the gym and the wake alarm back by itself. A wake time asked for on one day rings as an alarm even if the usual one is off or quiet.
3. **A commitment has a trip, `tripMinutes`** (0 to 240, weekly ones too). When to leave is the start, less the minutes to be early, less the trip. The alarm rings the steps before that.
4. **One page sets it up**, worked backwards from when to be there: + › Gym and more › Be somewhere on time. "+ Add to this day" in My rhythm opens the same page on Every week, so nothing is saved until it is set. Deleting is the usual two taps and Undo.
5. **With a trip, the list counts down to leaving, then to the start.** "Head out" is an item between the steps and the arrival. It can be swiped with steps still open, and taken back with Not yet. Leaving is kept on the run as `leftAt`. On the way, ahead or behind is how early you left.
6. **"Leave in 5 min" comes five minutes before leaving**, while the list is open or its alarm went unanswered: one short sound, with the steps still open, Show my list and I'm heading out. It is a card over the app in use, or a notification when the phone is locked. It is not a ringing alarm.
7. **The usual alarm before it says when to be home by**, on days that have both.
8. **Only the very same steps carry over**: the same step with the same words, ticked earlier that day, even after the gym. Teeth stay brushed, getting dressed for the gym is not getting dressed for a movie. The alarm never moves because of ticks.
9. **Today shows tomorrow's from 5 pm.** My rhythm's strip marks a day with one with a ring, and lists dates past the week under Later on.
10. **Trends leaves these out of "on time"**: they have no usual time to compare with. Their steps count toward how long each really takes (Didi, 2026-12-30; at first they were left out altogether, and so was getting ready on its own). A step on any list counts for the commitment's step with the same words, as in 8. One ticked within seconds of the one before it has no known time, so it shows only its plan instead of "0 min".

## Reasons

- One kind of commitment keeps the alarm plan, the list, the floating card, the widget, edit, delete and Undo on the paths they already have.
- Keeping the day's changes on the thing that asked for them leaves nothing to clean up, and no second place that can disagree.
- Being late is decided by when you leave, not by when it starts, so that is what the minutes show.

## Consequences

- A one-time commitment counts toward the limit on commitments until its day is over. While all alerts are paused it doesn't ring either, and the page says so.
- An older app shows one as a commitment on no days, and drops the new fields if it saves the routines.
- It starts and ends on one calendar day, and its alarm rings that same day. Its list closes an hour after the start if nobody says they are there.
- The phone still holds one list at a time.
