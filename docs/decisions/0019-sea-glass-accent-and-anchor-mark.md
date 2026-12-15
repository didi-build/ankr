# 0019. Use Sea glass as the one accent and a ship's anchor as the mark

- **Status:** accepted
- **Date:** 2026-12-15
- **Related:** [0015](./0015-port-rhythm-as-picked-design.md) (its Tangerine colour is replaced here; everything else in it stands), [design brief](../../design/BRIEF.md)

## Context

While designing the landing page, Didi framed Ankr as a routine anchor: food is the first anchor, with sleep and movement next. The page's imagery plays on a ship's anchor. Didi compared four accents on the page (Tangerine, Harbour blue, Sea glass, Brass), picked Sea glass, and asked for the app to match the page so the brand is consistent.

## Decision

- The one accent is Sea glass `#14B8A6`. Text on it is `#042F2B`; accent-coloured text is `#0F766E`; the soft tint is `#D5F5F1` with `#0D6B63` text. The tokens live in `components/rhythm-base/rhythm.css`.
- The mark is a ship's anchor drawn as a stroke icon. It is the app icon (`scripts/make-app-icons.ts`) and the landing page logo.
- Rhythm's other choices (monochrome base, one accent only, Hanken Grotesk, motion rules) are unchanged.

## Reasons

- Sea glass reads as nautical and calm, which suits the anchor idea better than orange.
- Every pair passes WCAG AA: `#042F2B` on `#14B8A6` is 5.8:1, `#0F766E` on `#F4F4F2` is 5.0:1, `#0D6B63` on `#D5F5F1` is 5.5:1. White on Sea glass is only 2.5:1, so it is never used.

## Consequences

- Screens keep using the `--r-*` tokens, so most of the app changes colour with the token edit alone. The few hard-coded icon strokes were updated by hand.
- The gallery screenshots change colour, which is expected for this PR.
- Phones that installed Ankr pick up the new icon when the browser next refreshes the manifest, which can take a day.
