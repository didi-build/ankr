# 0044. A routine can be started right away against a time

- **Status:** proposed
- **Date:** 2026-12-26
- **Related:** [0033](./0033-shared-routines.md) (shared routines), [0038](./0038-not-today-and-lists-that-end.md) (Not today), [0042](./0042-any-time.md) (at any time, today), [0043](./0043-just-once.md) (trips, and counting down to leaving)

## Context

Sometimes there is no time to plan: "I need to be somewhere in 30 minutes", or "ready in 10" (Didi, 2026-12-26). A routine could be started now, but only without a time. Something set just once has a time, but starts with an alarm and a page of choices. Didi approved a prototype and wants to tune it by using it.

## Decision

1. **"Get ready now" is on top of + › Gym and more**, with 10, 20, 30 and 45 minutes. It isn't there without a shared routine that has steps.
2. **One page before it starts:** ready or there, how long, which routine, and its steps. Being there adds a trip. Start opens the list at once, with no alarm.
3. **It always starts.** The page says when the steps don't fit, by how much, and when you would really be ready. It never picks what to drop.
4. **Steps are left out for this once.** They come in as skipped, struck through on the list, and a tap brings them back. They don't count in "2 of 4 done". The routine isn't changed.
5. **It is a run made by hand** (ADR 0042) of a routine, whose `once` also has `aim`: `ready` or `there`. The time is the plan's `startAt`, and the trip is its `leaveAt`. No new table, route or migration.
6. **The list counts down** to being ready, ending on "I'm ready"; or to leaving and then to being there, ending on "I'm there". It closes an hour after the time if nobody says so.
7. **The five-minute banner** (ADR 0043) also comes before the time to be ready by. It is left out when the list started ten minutes or less before that time, or before leaving.
8. **Today shows the steps, then "Ready" or "Got there"**, with how early. Being past the time isn't mentioned there, or at the finish.

## Reasons

- With minutes to spare, choices made ahead (the usual routine, all its steps, no alarm) are worth more than a page that asks for everything.
- Reusing the run made by hand keeps the list, the floating card, the widget, ticks carried over, delete and Undo on the paths they already have.
- An app that refuses to start, or quietly drops a step, is no help when someone is already in a hurry.

## Consequences

- An app from before this shows such a run as a routine done on its own.
- Steps done earlier that day don't count, unless all of them were done: then the routine starts afresh (ADR 0042).
- The phone holds one list at a time, so starting this ends one that is open. Its ticks are kept.
- Which routine was picked last, or how long the trip was, isn't remembered yet.
