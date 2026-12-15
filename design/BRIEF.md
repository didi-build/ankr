# Design brief

Ankr's design is **Rhythm**, picked and locked by Diadem on 2026-12-14 after four rounds of prototypes ([ADR 0015](../docs/decisions/0015-port-rhythm-as-picked-design.md)). Its components are in `components/` and its screens in `screens/`; this brief records the fixed choices behind them. Sources: the Rhythm design system artifact and the "design as code" prototype listed in ADR 0015.

## 1. Product and users

One person (Diadem) logging meals and snacks on an Android phone, to see the rhythm of the day: when they ate, and the space between meals. Snap a photo and the time is saved automatically; the app always shows one next step (when the next eating window opens). Phone first, used many times a day, often one-handed.

## 2. Personality

Bold, calm, gentle. Not clinical, not gamified, not judging.

## 3. References and anti-references

- Learn from: big-number "Studio" layouts (hierarchy from heavy type), vertical day timelines, real photos as the colour.
- Avoid: calorie trackers and diet apps (scores, streaks, red "missed" states); multi-colour palettes (sage/oat, peach and cocoa, journal and daylight looks were rejected).

## 4. Visual system

All **Locked**.

- Colours: monochrome base plus one accent, Sea glass (changed from Tangerine on 2026-12-15, ADR 0019). Tokens are CSS variables in `components/rhythm-base/rhythm.css`:
  - `ground` `#F4F4F2` (screen), `surface` `#FFFFFF` (cards, sheets), `ink` `#0D0D0D`, `ink-muted` `#6B6B65`, `line` `#E2E2DE`.
  - `accent` `#14B8A6`, fills only: camera and Save buttons, live timeline segment, next-window node, switch on.
  - `accent-text` `#0F766E` for accent words and numbers; `on-accent` `#042F2B` for text on the accent (never white: 2.5:1).
  - `accent-soft` `#D5F5F1` with `accent-soft-text` `#0D6B63` for quiet accent chips and tiles.
  - Never two colours together. States use weight, ink and the accent, never red or green.
- Type: Hanken Grotesk only, weights 500, 600, 700 and 800, as font files in `components/rhythm-base/fonts/` (SIL OFL, `LICENSES/hanken-grotesk-OFL.txt`). Headline 40px/800; the screen's one big number up to 76 to 88px/800; times in tabular numerals.
- Spacing: 4px base. Screen side padding 24px (16px around card lists).
- Radius: 12px photos in stacks, 14px entry cards, 20px sections and tiles, 28px sheet tops, pills 999px.
- Depth: mostly contrast (white cards on warm ground). Photo stacks get a soft shadow so layers read. Main accent buttons never get a drop shadow or glow; they use **Orbit** (a bright arc circling the edge).
- Light theme only in v1 (dark tokens exist in the design system; not built).

## 5. Layout and platform

- Phone width, full height (`100dvh`). Installable web app later (ticket 9).
- Bottom nav: icon-only segmented capsule, Today / Days / Add (Add moved to the end on 2026-12-15 so Today and Days are swipe neighbours), with a white thumb that slides. Swiping sideways on a page moves between Today and Days. Settings is pushed from Today's sliders button and has no nav.
- Opening the app lands on Today. Only the home-screen shortcut ("Log food") opens Add directly.
- Overlays (Today's entry pager, Days' bottom sheet) hide the nav while open.

## 6. Motion

- Animate only when it helps. Many-times-a-day actions (tabs, scrolling) get press feedback only (scale 0.97).
- Enter with ease-out `cubic-bezier(.23,1,.32,1)`; exits are faster; moves on screen use `cubic-bezier(.77,0,.175,1)`; sheets `cubic-bezier(.32,.72,0,1)`. Never ease-in, never scale from 0.
- Only `transform` and `opacity` (a small blur may mask a crossfade).
- Signature moments: countdown digits pop in, the live segment grows, Orbit arc on main buttons, a self-drawing check on save, photo stacks that fan and flip.
- Reduced motion: nothing moves; steps and sheets crossfade.

## 7. Voice and words

Short, warm, plain, second person. Suggest, never instruct. "Next: snack. In 48 min." "No rush." "Whenever you're ready." Never "missed", "overdue", "great job", exclamation marks, emoji, calories or scores. Entries are named from the time of day (Breakfast, Lunch, Dinner, or a Morning, Afternoon, Evening or Late snack); there is no meal or snack picker. Saving labels end with "…". The app is called **Ankr**.

## 8. Components and patterns

In the gallery: NavBar, Timeline, PhotoStack, OrbitButton, Button, Chip, Segmented, Toast, Viewfinder, ReviewStack, DayStrip, WeekDots, TrendSummary, SettingsList, plus the full-screen EntryPager and EntrySheet (shown in their screens). Photos without a URL draw a plate placeholder, so sample content needs no image files.

## 9. Accessibility

Text meets 4.5:1 on its ground (large type 3:1). Every icon-only button has a label. Focus is a 2px `accent-text` ring. Touch targets at least 44px. Toasts are announced politely.

## 10. Do's and don'ts

- Do: lead every screen with the one next step; show gaps as distance and as plain durations.
- Don't: show calories, macros, scores or streaks; build entry editing or edit history (not v1); show wake-up time (not v1).
- Outside the app and not in v1's screens: the Android home-screen widget (parked question) and lock-screen nudges (later milestone).
