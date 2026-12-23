# 0039. A missed commitment leaves the day, and what was done of its routine stays

- **Status:** proposed
- **Date:** 2026-12-23
- **Related:** [0033](./0033-shared-routines.md) (shared routines), [0038](./0038-not-today-and-lists-that-end.md) (a commitment that didn't happen isn't shown)

## Context

0038 took a missed gym off the day, with everything ticked for it. Didi would like to still see the part of the routine that got done: with 4 of 6 ticked and no gym, Getting ready stays on Today without the gym (2026-12-23).

## Decision

1. **A shared routine with a step ticked stays, under its own name**: "Getting ready · 2 of 3". It opens to the ticked steps with their times. With nothing ticked, nothing shows.
2. **The commitment's own tasks go with it.** Packing the gym bag says nothing on a day without the gym.
3. **Looking back shows the same**, as a tile with a check instead of the flag, at the time of the last ticked step. Didi named only Today; this is an assumption.
4. It applies to "Not today" and to a list that ended by itself.

## Consequences

- A run doesn't keep which routine a task came from, so this goes by today's settings. If the gym stops using Getting ready, past missed days stop showing it.
