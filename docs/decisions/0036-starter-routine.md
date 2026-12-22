# 0036. "Getting ready" comes ready-made, and the starter gym uses it

- **Status:** proposed
- **Date:** 2026-12-22
- **Related:** [0033](./0033-shared-routines.md) (shared routines), [0032](./0032-my-rhythm-day-timeline.md) (the day timeline)

## Context

On the first look at routines on the phone, Didi found it unclear what the pieces are: the timeline said "Get ready, 5 steps before Gym" while the Routines card under it was empty. Didi asked for "Getting ready" to be a seeded routine for everyone and the gym a seeded commitment, so the building blocks explain themselves (2026-12-22). The gym was already a starter; its five tasks were all its own.

## Decision

1. **A new account starts with "Getting ready"** (brush my teeth, put on clothes) used by the starter gym, which words the second one "Put on gym clothes" and adds three tasks of its own. Its tasks, minutes and ring time are what they were, and it is still on no days.
2. **Settings from before get it too, once, when they are read** (`withStarter`, on the server and the phone). It is made from the gym's own teeth and clothes steps, as they are named, timed and filled in there. Nothing is added, moved, reworded or retimed, so no alarm moves, and the tasks keep their ids, so past days still match. If neither step is there, the routine is shown and used by nothing.
3. **Someone who already made a routine gets none.** `starterGiven` is saved with the settings, so deleting the starter is for good.
4. **The timeline names the get-ready stop after its routine** ("Getting ready", "2 steps, and 3 just for Gym"), with the same small mark shared steps have. It still opens the commitment, where all the steps are in order. With several routines it is "Get ready" and lists them.

## Alternatives considered

- **Rewrite the saved rows with a migration.** It would be a second copy of the rule in SQL, and wouldn't reach settings waiting on a phone. Reading gives the same answer every time, and the next save keeps it.
- **Add the usual steps to every gym.** Simpler, but it would move alarms and could double a step someone already has.

## Consequences

- An app from before this doesn't send `starterGiven`. If it deletes the starter, a newer app brings it back once.
