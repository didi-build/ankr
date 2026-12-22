# 0033. Shared routines: set up once, used by several commitments, copied into each on save

- **Status:** proposed
- **Date:** 2026-12-22
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (commitments and their get-ready tasks), [0032](./0032-my-rhythm-day-timeline.md) (their settings)

## Context

Each time commitment owns its get-ready tasks, so "brush teeth, rinse face, put on clothes" has to be typed again for the gym, for meeting friends, and for anything else. Didi wants routines that are modular: set up once, and used by several commitments (2026-12-22; canvas "Ankr reusable routines"). Didi's decisions on it:

- A commitment can **change a shared step just for itself** ("Put on gym clothes" for "Put on clothes"). It is still the same step, shown differently there.
- Inside a commitment everything is **one flat list**, in settings and on the live checklist: no routine headings, and shared steps can be moved among the commitment's own.

The alarm, the checklist, the floating card and Looking back all read a commitment's plain list of tasks, some of it in native code that runs with the app closed.

## Options considered

- **Store only references, and put the list together when it's read.** Nothing to keep in step, but every reader (server, Dart, native) needs the same joining rules, and a commitment's own order still has to be stored somewhere.
- **Copy the steps in once.** Simplest, but a later change to "Getting ready" reaches nothing, which is the point of sharing it.
- **Keep full copies, each linked to its step, and refresh them on save.** Chosen: readers see the plain list they see today, and the rules live in one function.

## Decision

1. **The routines blob gains fields** (no migration, ADR 0031 decision 2): `shared`, a list of up to 10 routines (`id`, `name`, `tasks`); on a commitment, `uses`, the routines it uses, each with the ids of the steps `leftOut` there; on a task, an optional `link` (`routineId`, and which of `name`, `minutes` and `items` were `changed` just there). A linked task has its step's id, so a step keeps its history across edits.
2. **`syncShared` refreshes the copies** each time settings are saved, on the phone and again on the server (`src/core/routines.ts` and the Dart twin, checked through `core-cases.json`):
   - a linked task takes its step's name, minutes and items, except those changed just there;
   - a step added to a routine joins every commitment using it, right after the step before it in the routine (or before the one after it), unless it was left out; a routine just added goes to the top, in its order;
   - a step removed from a routine leaves every commitment using it;
   - a commitment's own task that already has a step's id stays, and the step isn't added again (ids are unique in a commitment);
   - deleting a routine keeps its steps in each commitment, as that commitment's own.
3. **A commitment's order is its own.** The routine's order is only where its steps start; `syncShared` never moves a task.
4. **A change that breaks a commitment is refused**, for example a longer step that would make an alarm ring before midnight, or a commitment going over 20 tasks. The rules are `validRoutines`, run after the refresh.
5. **Routines don't hold other routines** for now: a routine's steps can't be linked.
6. **A commitment's page shows its tasks as one plain list** (name, small items under it, rough minutes, a handle to drag). A tap on a task opens a sheet with its name, "Takes about", its small items under "Don't forget" and "Remove this task". This replaces editing everything on the row (ADR 0031), which cut off names and had no room for what a shared step needs.
7. **A Routines card on My rhythm** lists the routines; each has a page with its steps and "Used by". "+ Add a routine" on a commitment turns one on or off there, or makes one from tasks the commitment already has: they keep their ids, their place and so their history. Shared steps carry a small mark. A shared step's sheet says a change is just for this commitment; it counts as changed while it differs from the routine's step, and "Use the usual one" or typing the same words makes it follow again.

## Consequences

- The alarm plan, the native checklist and Looking back need no change to ring for and show shared steps.
- `PUT /api/routines` accepts the new fields as optional, so an app from before this can still save. It doesn't know them, so a save from it drops the shared routines; every commitment keeps its steps, as its own.
- Changing a shared step moves the alarm of every commitment using it. The routine's page lists those commitments with their ring times, which move as the step changes.
- A past run keeps the tasks it ran with, so editing a routine doesn't rewrite history.
- Export carries the new fields with the routines.
