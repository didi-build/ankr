# 0037. The order can change on the live checklist, for that time only

- **Status:** proposed
- **Date:** 2026-12-22
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (the checklist), [0033](./0033-shared-routines.md) (one flat list), [0035](./0035-small-items-ticked-live.md)

## Context

Didi wants to change the order of the tasks both in settings and while using the list (2026-12-22). Settings has it. Live, a tap only brings a task up to be done now.

## Decision

1. **Hold an open task and drag it.** There is no handle, so the locked look stays; the row lifts and the phone gives a small buzz. A sideways swipe and a tap do what they did.
2. **It changes this checklist only.** The usual order in My rhythm stays, since a one-off morning shouldn't rewrite the plan. This is an assumption Didi has been told of and hasn't confirmed.
3. **What is first is what's now.** Dropped above the current task, a task becomes current, just before it. The current task dragged down gives way to the first open one. Done and skipped tasks don't move.
4. **The phone's checklist decides** (`CommitmentRun.move`), as for every step. The screen shows the same move at once (`ReadyRun.moved`), so the row doesn't jump back while it waits.
5. The floating card has no list, so nothing drags there; it follows the new order.

## Consequences

- The move rule is written in Java and in Dart; a change to one needs the other.
- A list longer than the screen doesn't scroll while a task is dragged.
