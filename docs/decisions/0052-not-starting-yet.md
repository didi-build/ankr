# 0052. "Not starting yet" opens the list without timing its first step

- **Status:** superseded by [0054](./0054-mental-preparation.md)
- **Date:** 2026-12-30
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (the alarm and its checklist), [0046](./0046-lists-end-on-heading-out.md) (the falling-behind buzz)

## Context

Trends said brushing teeth takes 7 minutes, not 4. Didi pointed out why (2026-12-30): when the getting ready alarm rings, Start is the only way to see the list, so it is pressed before really starting. The first step's time counts from there. Didi asked for an easy way to say "not starting yet" that still opens the list.

## Decision

1. **The alarm has a third choice, "Not starting yet"**, on the full screen, the banner and the notification. It stops the alarm and opens the same list as Start.
2. **No step's time counts until Start is tapped on the list.** The first step says "Not started" and has a Start button, on the full list and on the floating card. The countdown runs as always, since the time to be there hasn't moved.
3. **When getting ready started is when that Start was tapped**, on the day too.
4. **A step swiped done without tapping Start is done, with no time recorded.** The next step's time counts from then. Skipping a step, or tapping another one, isn't a start.
5. **One small buzz at the last moment that leaves time for every step**, if it still hasn't started: the falling-behind buzz (ADR 0046), naming the first step.
6. **Logging food for the eating step is a start** by itself.

## Reasons

- An unknown time is better than a wrong one: Trends already leaves out steps without a start time, so averages stay true even when Start is forgotten.
- "In 5 min" asks to be rung again. This is for someone who is up and wants to see what's ahead.

## Consequences

- The server and its data don't change: a step's `startedAt` could already be null.
- Times recorded before this stay as they were, so the first step's average comes down as new days replace the old ones (four weeks).
- A list started by hand (ADR 0042, 0044) has no alarm, and still begins at once.
