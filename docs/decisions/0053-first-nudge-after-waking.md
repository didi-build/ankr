# 0053. The first food nudge waits until after waking up

- **Status:** proposed
- **Date:** 2026-12-31
- **Related:** [0022](./0022-nudges-ring-on-the-phone.md) (the 9:30 morning nudge), [0031](./0031-wake-alarm-and-time-commitments.md) (the wake alarm), [0049](./0049-skip-the-next-one.md) and [0050](./0050-move-the-next-one.md) (one day skipped or moved), [0047](./0047-choose-when-to-eat.md) (when a meal lands on a plan)

## Context

The morning nudge was always at 9:30, set before the wake alarm existed. Didi saw the conflict (2026-12-31): with a wake-up time after the first food nudge, it rings while they are still asleep. The 30 minutes below is an assumption Didi hasn't confirmed.

## Decision

1. **The first food nudge is at 9:30, or 30 minutes after the day's wake-up time when that is later.** Up at 9:00 or earlier, nothing changes.
2. **The wake-up time is that day's own**: its weekday's, moved just once, or set by something just once. A day with no wake alarm, or with it skipped, keeps 9:30.
3. **One rule, `firstMealMinutes`, answers it everywhere**: the alarms on the phone, the server's list, My rhythm's First meal, the wake alarm's "until breakfast", and which meal lands on a plan.
4. **The nudge names the meal it is by then**, so after a noon wake-up it says lunch.

## Reasons

- 30 minutes covers every snooze (9 + 7 + 5 + 3 = 24 minutes), so the nudge doesn't ring between them.
- It follows the planned time, not the "I'm up" tap: the alarm is set the day before and rings with the app closed.

## Consequences

- Waking up later than planned, past the snoozes, can still meet the nudge. So can sleeping in on a day whose wake alarm is off or skipped.
- Nudges after a log don't change.
- A phone with an app from before this keeps 9:30 until it updates.
