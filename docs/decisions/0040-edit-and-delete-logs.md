# 0040. Notes can be changed, and logs, gyms and wake-ups deleted with an Undo

- **Status:** proposed
- **Date:** 2026-12-24
- **Related:** [0010](./0010-offline-first-with-phone-made-ids.md) (phone-made ids, the outbox), [0031](./0031-wake-alarm-and-time-commitments.md) (runs), [0039](./0039-missed-commitment-keeps-its-routine.md) (what a day shows)

## Context

Some logs are accidents, such as a gym from trying out the alarm's real button. Didi asked to edit a food log's description and to delete entries, on Today and Looking back, and approved a playable prototype (2026-12-24). Until now an entry could only be created.

## Decision

1. **There is one way, for everything that can be changed:** open it, tap the Edit at its top right, and the same sheet comes up. It says what it is, holds what can change, has one button, and has Delete at its foot in quiet grey words. Nothing on Today or Looking back itself says delete.
2. **What the sheet holds:** a food log has its note and Save. A gym or a wake-up has nothing to change yet, so it says that the plan in My rhythm and its alarms stay, with Done. Only something that happened gets an Edit, not a plan or a running checklist ("Not today" lets that go, 0038).
3. **Delete takes two taps, then Undo stays for 7 s.** The words turn into a red "Tap again to delete", and calm down after 4 s without a second tap.
4. **The phone holds the delete until Undo runs out**, then puts it in the outbox. The day shows it as gone at once. Leaving the app, signing out, or another change sends it straight away. What still waited to send for that log is dropped, so a log deleted offline never uploads its photos.
5. **The server gets two routes:** `PUT /api/entries/{id}/note` replaces the note, the last change winning, and `DELETE /api/entries/{id}` removes the photo files, then the rows. Both can be repeated safely.
6. **A deleted run leaves a mark.** The phone sends the run once more as `{ kind, commitmentId, deleted: true }` through the existing `PUT /api/runs/{id}`. It replaces everything the run held, and no later copy replaces it.
7. **No history is kept.** A new note replaces the old one.

## Reasons

- Didi asked for one consistent way with Delete further out of sight (2026-12-24), after a first version deleted a log in its sheet, a gym in the page and a wake-up in a popup. "Edit" is a word because three dots alone went unseen.
- Holding the delete on the phone keeps Undo simple: nothing has to be restored, on the server or in photo storage.
- A run needs the mark because its alarm code on the phone can still send a later copy (the "Still up?" answer), and because Today would otherwise show the gym as still to come. An entry has no second author, and its requests leave the outbox in order.
- Files before rows, as in Delete account (0020): a failure in between leaves an entry the retry can finish, never orphan photos.

## Consequences

- Names, gaps, the countdown, nudges and the widget follow by themselves, since all of them are worked out from the day's logs.
- A deleted run still says which alarm and which day it was, until the account is deleted. Export includes the mark.
- D1's backups keep deleted rows for up to 30 days (0020).
- If the app is killed within the 7 s without Android telling it that it left the screen, the log comes back and has to be deleted again.
- Getting ready kept from a missed gym (0039) is deleted with the whole run, along with any other routine ticked for it.
- The web app shows changes but can't make them.
