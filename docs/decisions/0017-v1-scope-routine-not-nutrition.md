# 0017. Scope v1 to logging and routine, not nutrition

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0011](./0011-day-rules-in-shared-core.md), [architecture overview](../architecture/overview.md)

## Context

Ankr replaces a dietitian food log that Didi now uses without a dietitian. The goal is to look back at eating patterns and keep a gentle routine (mechanical eating first: three meals and two snacks a day, every 3 to 4 hours), not to judge food.

## Decision

1. **v1 is:** photo logging (several photos per entry, auto time, auto name, optional note, join the last entry), Today (timeline, gaps, countdown, Going to bed), Days (Photos and Trends), sign-in, offline logging, an installable app whose shortcut opens Log food, and Settings (time zone, cutoff, privacy).
2. **Opening the app** lands on Today; the home-screen shortcut opens Log food directly.
3. **Tone:** gentle and non-judgmental. No calories, macros, scores or red warnings.
4. **The app always says the one next step;** a plan recalculates, it never "breaks".
5. **Not in v1:** nudges and lock-screen reminders (next release), editing entries with edit history, wake-up capture, a real Android widget (unless answered before ticket 9), Rhythm targets for nudges.
6. **Out of scope until Didi works with a dietitian again:** nutrition, macros, food tagging.
7. **Roadmap after v1:** nudges, then sleep, then movement.

## Reasons

- A small v1 that Didi uses daily teaches more than a broad one.
- Nutrition features should follow a dietitian's guidance, not guesses.

## Consequences

- The data model leaves room for edits (`entry_revisions`) and nudges (settings) without changing v1 tables.
- Requests for nutrition features go to the backlog, not into v1 tickets.
