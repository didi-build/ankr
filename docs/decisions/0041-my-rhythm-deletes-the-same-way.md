# 0041. My rhythm deletes the way Today does

- **Status:** proposed
- **Date:** 2026-12-24
- **Related:** [0040](./0040-edit-and-delete-logs.md) (one way to edit and delete), [0033](./0033-shared-routines.md) (tasks, small items and shared routines)

## Context

ADR 0040 gave Today and Looking back one way to delete. My rhythm still had three: a "Remove Gym" button with a second tap and no Undo, "Remove this task" in one tap with an Undo line in the page, and a bare × on each small item. Didi asked to match them (2026-12-24).

## Decision

1. **Delete sits at the foot of where something is edited**, in the same quiet grey words with the same two taps: under a commitment's page, a routine's page and a task's sheet. These are edited in place, so they need no Edit button.
2. **A small item shows Delete beside it only while its name is being edited**, in place of the ×.
3. **Everything deleted gets the same Undo bar** for 7 s, a whole commitment or routine too. It works after leaving the page.
4. **The word is Delete.** A shared step taken off one plan says "Leave out of gym", since the step itself stays.

## Reasons

- Undo here puts back all the settings from before, so the next change to them ends it. Unlike a deleted log, the change is saved at once: the settings are one document, and the alarms on the phone should follow what the screen says.

## Consequences

- Turning a routine off for a plan is still one tap, since it is a switch, and shows the same Undo bar.
