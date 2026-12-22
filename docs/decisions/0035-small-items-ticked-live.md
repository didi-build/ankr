# 0035. A task's small items are ticked live, and the task waits for them

- **Status:** proposed
- **Date:** 2026-12-22
- **Related:** [0031](./0031-wake-alarm-and-time-commitments.md) (the checklist; changes decision 18), [0033](./0033-shared-routines.md) (where the items are set up)

## Context

A get-ready task can carry small items ("Protein bar" under "Pack my gym bag"). On the live checklist they were plain text, so a task could be swiped done with things still not packed. Didi asked (2026-12-22) for them to be something to interact with, for the swipe to be refused until each one is answered, for "not doing it" to be an answer given the same way as for a task, and for a way back from a mistake. Didi picked the look from three options: small dots on a line.

## Decision

1. **Each item is open, done or skipped.** Tap it or swipe it right to tick it; swipe it left to skip it. A ticked one swiped left shows **Not done**, like a done task. A tap brings a skipped one back.
2. **A task isn't done while an item is open.** The swipe gives a little, springs back, and the line above the name says "Tick or skip these 2 first". Answering the last item doesn't finish the task: that stays a swipe of its own. Skipping the whole task needs no answers.
3. **Not done on a task makes it current again**, with its items as they were (before, the current item stayed), because it was reopened to be finished.
4. **The rule lives in the phone's checklist** (`CommitmentRun.java`), since the app's screen and the floating card both act on it. The screens also know it, only to answer the swipe. The floating card shows the same dots, so a task can be finished from there too.
5. **Items are addressed by their place in the task**, because two can have the same name. A saved checklist keeps their states in `itemStatus`, beside the names in `items`, so one begun before an update still opens, with every item open.
6. **Item states stay on the phone.** The run sent to the server is unchanged. Looking back shows tasks, not items.
7. A later task lists its items on one line under its name, so what's coming can be seen.

## Alternatives considered

- **Finish the task when its last item is answered.** Fewer swipes, but a task is often more than its items, and it would end without being asked to.
- **Save item states on the server.** Nothing shows them, so it would be personal data kept for no use.
- **Leave the floating card as text.** Its swipe would be refused with no way to answer there.

## Consequences

- The rule is written in Java, and its Flutter test runs against a copy played in Dart (`FakePhoneReady`). The repository has no Java unit tests, so a change to one needs the other checked by hand.
- A task with many items makes the floating card tall; it can still be made small.
