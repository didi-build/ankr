# 0015. Port the Rhythm prototype as the already-picked design

- **Status:** accepted (Foreman's acceptance of a single-option design item is still to confirm)
- **Date:** 2026-12-14
- **Related:** [0004](./0004-component-gallery.md); Foreman's ADR 0120; [design workflow](../design-workflow.md)

## Context

Foreman's design track has a Designer build two options and Diadem pick one. For Ankr the design was explored before the repository existed: several rounds of prototypes ended with Didi picking and locking the "Rhythm" design system and a full working prototype on 2026-12-14. Building two new options now would redo a decision already made.

## Decision

1. Rhythm is the design. Its fixed choices: a monochrome base with one accent, Tangerine `#FF5B1F` (text on orange is near-black `#160A04`; orange text uses `#C2410C`); Hanken Grotesk 800 for bold type; a home that is a day timeline of meals as photo stacks, with the gaps between them and a big countdown; an icon-only segmented capsule nav (Today / + / Days); the "Orbit" main button with no glow; the Viewfinder layout on Add; motion that follows the collected design rules (ease-out enter, quick exits, reduced motion respected).
2. Ticket 2 is one design item: write `design/BRIEF.md` from the Rhythm design system, then copy the prototype's components and screens into `components/` and `screens/` with no second option. Foreman then locks the screens pixel for pixel.
3. Editing entries is not part of the design for v1; the edit and history board stays marked "Later".

## Reasons

- The pick already happened with Didi, on real screens; a second option would be busywork.
- Locking the ported screens keeps later developer tickets from drifting from what Didi approved.

## Consequences

- If Foreman does not accept a single-option design item, ticket 2 needs another route (for example a design item whose second option is a documented no-op). This is an open question before ticket 2.
- 2026-12-15: to keep the build moving, Diadem chose to port Rhythm in an ordinary pull request first and settle the Foreman question afterwards. The port is the same either way; until Foreman takes the screens through its design track, nothing locks them pixel for pixel, so later tickets keep to them by review.
- Any later design change updates the prototype and the repository together.
