# 0031. A wake alarm and time commitment alarms, set up in My rhythm and recorded per morning

- **Status:** proposed
- **Date:** 2026-12-20
- **Related:** [0010](./0010-offline-first-with-phone-made-ids.md) (phone-made ids, idempotent PUTs), [0027](./0027-nudge-settings-and-account-sheet.md) (settings blobs read leniently), [0029](./0029-port-the-android-app-to-flutter.md) (shared JSON cases, the alarm planner)

## Context

Didi locked the design on 2026-12-20 (prototype board "Ankr time commitment alarms board"; build plan doc "Wake alarm and time commitments"). Two separate kinds of alarm:

- **The wake alarm** gets you up. It rings at a set time on set days. Slide the sun up to stop it. Snooze shrinks each ring (9, 7, 5, 3 minutes) and then goes away. Five minutes after you're up it asks "Still up?"; no answer within two minutes rings it again, with no snooze.
- **A time commitment** is something at a fixed time, such as the gym at 8:30 to 9:30. It has get-ready tasks, each with rough minutes. Its alarm rings early enough to do them all: **start − the tasks − a buffer** (8:30 − 25 − 5 = 8:00). It opens the get-ready checklist: ahead or behind = minutes until the start − the open tasks; each open task, in order, either fits (grey), would start but not finish (olive-gold), or wouldn't be reached (red). The checklist ends with "I'm at the gym".

Looking back later wants to know, per day, which tasks were done during the checklist, skipped, or done later, with times, and when you arrived, so it can compare real and planned task times.

## Decision

1. **The rules live in `src/core/routines.ts`, with a Dart twin** (`app/lib/core/routines.dart`), checked case for case through `test/fixtures/core-cases.json` (area `routines`): ring time, pace, task risk, which alarms apply on a day, the snooze ladder, and reading settings.
2. **Settings are one JSON blob per user** (`routine_settings`, migration 0004), like `alert_settings`: the wake alarm (`on`, time, days) and a list of commitments (name, start, end, days, buffer, on, tasks). It is read field by field with defaults, so a new field needs no migration; writes are checked strictly (`PUT /api/routines`). Days are a 7-bit mask, Monday = bit 0. With no row, the defaults apply: the wake alarm off at 7:45 every day, and a Gym commitment 8:30 to 9:30 with the prototype's five tasks on no days, so nothing rings until Didi sets it up.
3. **Each alarm's morning is one run** (`routine_runs`): a phone-made UUID, the local day it rang, its kind, a JSON body and the phone's `updatedAt`. A wake run records rang, snoozes, up and "Still up?" times. A commitment run records rang, "In 5 min" minutes, start, arrival or "no gym today", and each task's planned minutes, status (`done`, `skipped`, `later`) and times, with the task's name copied so history survives a rename. `PUT /api/runs/{id}` replaces the stored run only when its `updatedAt` is later (last write wins), so the phone can send the run again as it changes, through the outbox, and a late retry can't undo a newer change. Another user's id answers 409.
4. **The phone is the source.** Routines saved in Settings and each run go through the outbox (ADR 0010), so they work with no signal; the phone plans from the newest routines saved on it, else the server's last answer. `RoutinePlanner` (`app/lib/alarms/routine_planner.dart`) turns them into a week of alarms as instants (`routine_plan.dart`: wake alarms with what's coming up that day and breakfast at 9:30, commitment alarms with start, end and tasks) and hands the plan to the phone (`setRoutines` on `build.didi.ankr/alarms`), which keeps it (`RoutinePlanStore`) to arm the alarms with the app closed. The server stores what the phone sends, for Looking back, Export and a new phone.
5. **The wake alarm rings natively, in a foreground service** (`WakeAlarms`, `WakeRingService`, `WakeActivity` in the Android code). It arms the plan's next wake alarm as an alarm clock, and the morning's one timer (snooze end, "Still up?", no answer) the same way. While it rings, a foreground service of type `systemExempted` (the type for alarms that keep going in the background, allowed with exact alarms) plays the phone's alarm sound on the alarm volume, quieter first and louder each ring, vibrates, and shows the First light screen over the lock screen (full-screen intent) and over other apps (Display over other apps). So it keeps ringing with the app closed and even when Android has turned full-screen alerts off for Ankr (Didi's Samsung). Unanswered for 10 minutes it snoozes itself, or stops when no Snooze is left. Each change to the run is kept on the phone; the app takes them into the outbox when it opens or comes back (`takeRuns`/`doneRuns`, `app/lib/alarms/phone_runs.dart`).
6. **Commitment alarms ring the same way** (`CommitmentAlarms`, the same ringing service). While the phone is in use and Ankr may draw over other apps, a banner drops in at the top over the app (`CommitmentBanner`), leaving the app usable; otherwise the full screen shows (`CommitmentActivity`: minutes until the start, spare or short, the tasks with their risk colours, "Swipe to start"). "In 5 min" is offered while it still leaves time for every task. Start opens the app at `ankr://app/ready?run=<id>`, and the get-ready checklist carries the run on under that id. Only one alarm rings at a time; a commitment alarm that goes off during the wake alarm takes over the sound.

This is simpler than the six tables first sketched in the build plan (wake settings, commitments, tasks, wake runs, commitment runs, task events). The same facts are kept; they are grouped the way the phone reads and writes them, and nothing queries inside a run yet.

## Consequences

- Export includes `routines` and `routineRuns`; Delete account removes both tables (docs/privacy/data-map.yml).
- If Trends later needs SQL over task events, a migration can split them out of `body`.
- Times inside a run are UTC milliseconds; the day is the phone's local day of the alarm, not derived by the server (a run belongs to the morning it rang, whatever the cutoff).
