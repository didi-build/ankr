# 0011. Keep the day rules in one pure module shared by the phone and the Worker

- **Status:** accepted
- **Date:** 2026-12-14
- **Related:** [0010](./0010-offline-first-with-phone-made-ids.md), [0017](./0017-v1-scope-routine-not-nutrition.md)

## Context

Ankr's view of a "day" is not clock midnight: it follows Didi's routine. The phone needs the rules to show a log at once (even offline), and the Worker needs them to store the right `day`. Two copies would drift.

## Decision

The rules live in `src/core/`, pure TypeScript with no I/O, imported by both `src/app` and `src/worker`. Time comes in through a `Clock` port.

1. **Day start.** A day starts at the first log. v1 has no wake-up capture and no "I'm up" button.
2. **5 AM cutoff.** A log before the cutoff counts for the previous day. The cutoff defaults to 5 AM (`day_cutoff_minutes` = 300) and is adjustable in Settings.
3. **Day end.** Going to bed (offered after 9 PM) closes the day with `closed_by = bed`. If it isn't tapped, the day closes at midnight with `closed_by = auto`, checked the next time the app opens (no scheduled job in v1).
4. **Night logs.** A log after Going to bed and before the cutoff still counts for that day. It shows below the bedtime marker as "during the night". The day does not reopen and no countdown starts. No extra column is needed: such a log is one whose `started_at` is after the day's `closed_at`.
5. **Names.** An entry is named from its first photo's local time: Breakfast is the first log of the day before 11:30 (later ones are Morning snack); Lunch 11:30 to 2:30; Dinner 5:30 to 9:30; anything else is Afternoon, Evening or Late snack. There is no meal or snack picker.
6. **Gaps.** The gap shown on an entry is the time since the previous entry's first photo.
7. **Next window.** The countdown targets a window 3 to 4 hours after the last entry's first photo.
8. **Join the last entry.** A photo taken within an hour of the last entry's first photo (changed from about 45 minutes by Didi, 2026-12-14) is offered as part of it ("Add to 12:10 meal", the default) or as a new entry.
9. **Derived, not stored.** Names, gaps and windows are computed on each read. Only `day` is stored, computed by `src/core` at write time from `started_at`, `tz` and the cutoff.

## Reasons

- One module means the phone and the Worker can never disagree about which day a log belongs to.
- Pure functions with an injected clock are the cheapest, most thorough seam to test edge cases (midnight, time-zone changes, window edges).
- Deriving names and gaps lets the naming windows be tuned later without touching stored data.

## Consequences

- `src/core` must not import browser or Workers APIs.
- The naming windows are a first guess. Tuning them is a code change with unit tests, no migration.
- Changing the cutoff does not move entries already stored; only new writes use it.
