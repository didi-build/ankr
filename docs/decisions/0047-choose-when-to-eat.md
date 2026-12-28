# 0047. A plan asks when you will eat

- **Status:** proposed
- **Date:** 2026-12-27
- **Related:** [0011](./0011-day-rules-in-shared-core.md) (meal names and gaps), [0043](./0043-just-once.md) (Just once), [0044](./0044-get-ready-now.md) (Get ready now), [0045](./0045-list-as-a-header.md) (Log food beside the list), [0046](./0046-lists-end-on-heading-out.md) (falling behind)

## Context

Didi set a one-time plan for the next day, needed to eat that morning, and the list had no place for it. That made the plan hard to finish. Didi chose to have the plan save time for eating, picked the night before, changeable on the live list when running late, and asked for in "Get ready now" too (2026-12-26). The prototype was approved on 2026-12-27.

## Decision

1. **The question is "When will you eat?"**, with three answers: before I go (a step at the start, 20 minutes, changed in fives), bring it with me (a step at the end, "Pack something to eat", 5 minutes, also changed in fives; Didi asked to set it on 2026-12-28, it was a fixed 2 before), or I'll decide then (no step).
2. **It is asked only when a meal lands on the plan**: between when getting ready would start and the end. Today's next meal is the usual gap after the last log. On a day with no logs, meals go from 9:30, one gap apart, until 9 pm. Only breakfast, lunch and dinner count: a snack can wait, and asking about each would be noise.
3. **It is asked where the time is personal to that day**: a "Just once" plan, "Get ready now", and the live list of either. A weekly commitment is not asked about, since the day already goes around it.
4. **"Before I go" is chosen to begin with** when the meal lands before the start and there is time for it, because then the plan is what would keep you from eating. When the meal lands while you are there, nothing is chosen for you.
5. **Eating is a normal step** with the fixed id `eat`, and packing one with `pack`. So the alarm, ahead or behind, and the falling-behind buzz count them with no rule of their own.
6. **Swiping the eating step right opens Log food.** Once logged it says "Eating breakfast" and when, and a second swipe right finishes it. Swiping left means bringing it, with the usual 5 minutes to pack, which Change can set: it is never called a skip. Food logged from anywhere counts, and one logged longer ago than eating takes finishes the step.
7. **Food logged before the list starts comes in ticked**, with its time, if it was less than one gap before the alarm. The alarm stays where it was.
8. **On the live list a line above Log food says the choice**, and Change opens the same three. The first two say how far ahead or behind they leave you. "I'll decide later" says nothing, so not eating never looks like the quickest pick. The line goes once you have eaten, packed or left.

## Reasons

- Fixed ids need no change to the stored plan or to the server, and an older app shows both as plain steps.
- A tick on "Eat breakfast" with no log would leave the day saying nothing was eaten, so the log is what counts.

## Consequences

- The eating step can't be finished without a log. "I'll decide later" takes it off the list.
- "I'll decide then" is not stored. Opening the plan again shows it chosen because there is no step.
- An eating step ticked on one list is not carried to the next one that day, as teeth are: only a log does that.
