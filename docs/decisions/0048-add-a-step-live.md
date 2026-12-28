# 0048. A step can be added while a list runs, for that time only

- **Status:** proposed
- **Date:** 2026-12-28
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (the checklist), [0037](./0037-reorder-live.md) (order changed live), [0046](./0046-lists-end-on-heading-out.md) (how a list ends), [0047](./0047-choose-when-to-eat.md) (steps about food)

## Context

Didi asked for "a way to add things to the list as I go on" (2026-12-28). Until now the steps were fixed once a list started. The details below are assumptions Didi hasn't confirmed.

## Decision

1. **"+ Add a step" stands under the steps, before "Head out".** It opens one sheet: what it is, about how long it takes (5 minutes to begin with; one minute at a time up to 5, then in fives), and how far ahead or behind it leaves you, said before it is added.
2. **It goes last**, before the step out of the door where the list ends on one. What you are doing now stays current. A tap does the new step now, and holding it moves it, like any other step.
3. **It is for this list only.** The routine in My rhythm stays as it is, as with a changed order or time.
4. **It is a normal step.** The minutes, ahead or behind, the falling-behind buzz, the floating card and the widget count it with no rule of their own. Skipping it takes it out of the way.
5. **The phone's checklist adds it** (`CommitmentRun.add`), with an id of its own (`added-…`), so it is never taken for a step of another list.
6. **A list holds 20 steps**, the most the server takes of one run. One place is kept for food, and a full list doesn't show the button.

## Consequences

- What was added and done or skipped is on that day in Looking back, since a run records each step by name. Added and left open, it isn't: the run keeps the plan as it was when it rang.
- Once a list is over nothing can be added to it, except after Undo.
- A step that should come every time is still added in My rhythm.
