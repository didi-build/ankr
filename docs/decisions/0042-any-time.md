# 0042. A commitment or a routine can be started, planned or logged at any time

- **Status:** proposed
- **Date:** 2026-12-24
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (alarms, runs and the checklist), [0036](./0036-starter-routine.md) (Getting ready), [0038](./0038-not-today-and-lists-that-end.md) and [0039](./0039-missed-commitment-keeps-its-routine.md) (a commitment that didn't happen), [0040](./0040-edit-and-delete-logs.md) (edit, delete and Undo)

## Context

A run could only begin with its alarm. Didi missed the morning gym, wanted to go later that day, and had no way to say so (2026-12-24). They approved a prototype with these asks: steps ticked in the morning come back as done, Today and Looking back show each step at the time it was really done, and Getting ready can be done with no gym at all.

## Decision

1. **The + button opens on food, with a switch to "Gym and more".** It lists each commitment, each shared routine, and "Something else…", which only needs a name. Each opens one sheet with three ways: **Go now**, **Later today** (a time and an alarm), and **I already went** (only the time). Nothing in My rhythm changes.
2. **A run made by hand is a normal commitment run with `once`**: `{ of: "commitment" | "routine" | "other", timed, endAt }`. No new table, route or migration. "Later today" is such a run that hasn't rung (`rangAt` 0), saved through the outbox, so it works with no signal and shows on any phone.
3. **The alarm plan reads today's runs.** One set for later rings that day only, at its start less the steps left and the usual buffer. Getting ready alone rings at its own time. It rings even if the usual alarm is quiet or everything is paused, because a time was just asked for. A usual alarm stays quiet on a day the commitment was already gone to.
4. **Steps carry over within the calendar day.** A list starts with what was ticked earlier that day, under "Done this morning", and a swipe left offers "Do again". Arriving at a commitment uses them up. A routine that was done in full starts afresh.
5. **Each run records only the steps ticked on it.** The earlier ones are worked out from the day's runs (`carriedTicks`), never copied, so every step has one time and stays where it was done. A commitment counts both ("5 of 5 ready") and says "2 steps done this morning".
6. **When a missed commitment is gone to later, everything ticked the first time stays on the day**, not only its shared routine (ADR 0039).
7. **A list with no set time has no countdown.** It shows the minutes of steps left, and nothing on it is late. Left open, it closes after four hours; one with a time closes after the commitment's usual length.
8. **Today is one line of time.** Alarms, lists and commitments sit among the meals where they happened, and a gap with one in it is drawn in two pieces. Before the first log they still come first.
9. **Trends leaves these runs out of "on time"**, since they had no usual time to keep. Their steps still count toward how long each really takes.

## Reasons

- One kind of run keeps Edit, Delete, Undo, Export, the widget and the floating card working with no second path.
- Deriving the earlier steps means that deleting the morning's entry, or doing a step again, can't leave two copies that disagree.

## Consequences

- The phone holds one list at a time. Starting another by hand ends the open one, and its ticks are kept.
- Something set for later is for the same calendar day. Tomorrow and midnight crossings are not covered.
- Today itself doesn't offer a missed gym again; it is only in the + button for now.
