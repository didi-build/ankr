# 0054. Every list opens with "Mental preparation"

- **Status:** proposed
- **Date:** 2026-12-31
- **Related:** supersedes [0052](./0052-not-starting-yet.md) ("Not starting yet"); [0031](./0031-wake-alarm-and-time-commitments.md) (the alarm and its checklist), [0033](./0033-shared-routines.md) (shared routines), [0047](./0047-choose-when-to-eat.md) (eating in the plan)

## Context

"Not starting yet" (ADR 0052) kept the time before really starting out of the first step, but that time was then nowhere. After trying it, Didi asked for "an explicit step (forced at the beginning) because I want it timed. like a 'mental preparation' step" (2026-12-31).

## Decision

1. **Every get-ready list opens with a step called "Mental preparation".** It is a step like any other: current as soon as the list opens, timed, swiped right when done, and shown in Trends with its real length.
2. **It can't be moved, renamed or deleted**, and Get ready now can't leave it out. Only its minutes and its small items change. On the day it can still be swiped left, like any step.
3. **It replaces "Not starting yet".** The alarm is back to Start and In 5 min.
4. **It starts at 5 minutes** and each commitment keeps its own. A new list takes the minutes of the first commitment that has it. Alarms ring that much earlier.
5. **Starting on something else ends it.** Tapping another step, dragging one above it, or logging food as you eat marks it done at that moment. Eating before you go comes right after it.
6. **It is never carried over** from an earlier list that day: each list has its own.
7. **A list with no steps has none**, nor does one that is full (20 steps) or whose alarm would then ring the day before.

## Reasons

- One idea does the work of two: with a step to be in, there is no need for a list that is open but hasn't started, nor for a third button on the alarm.
- As a real task in the commitment, its length counts in the ring time, pace, falling-behind buzz, day and Trends with no rules of its own there.

## Consequences

- The step has a fixed id, `prep`. Reading and saving settings both put it first (`withPrep`, in `src/core/routines.ts` and its Dart twin), so existing commitments get it without a migration. Shared routines don't store it; a routine started alone gets it then.
- The first step's time in Trends now starts when "Mental preparation" ends.
- Runs from before this keep the plan they had.
- A list left waiting with "Not starting yet" while the app updates carries on as a started one.
