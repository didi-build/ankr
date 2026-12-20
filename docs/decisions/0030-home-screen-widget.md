# 0030. One home screen widget, drawn on the phone from a day plan the app hands over

- **Status:** proposed
- **Date:** 2026-12-19
- **Related:** [0029](./0029-port-the-android-app-to-flutter.md) (the Flutter app and its alarm planner), [0019](./0019-sea-glass-accent-and-anchor-mark.md) (Sea glass, the anchor)

## Context

Didi locked the widget design on 2026-12-19 (canvas "Ankr home screen widgets", board "v1 · the widget in three sizes"; spec in the project files, `widgets/widget-v1-spec.md`). One resizable widget, three sizes in v1:

- **1×1:** the gap since the last log ("2h / 40m"), a strip of Sea glass water at the bottom.
- **2×1:** the gap and "since lunch", Sea glass water on the right side with the anchor.
- **2×2:** the gap, the day's rope (first log on the left, the anchor always at the right end = now, knots spaced by time) and the water with "TAP TO LOG".

A tap anywhere opens Log food (since ADR 0031 decision 12, only a tap on the water does; the white part opens the app). Its words follow Today: midday ("since lunch"), a window open ("Snack time", in accent text), before the first log ("Breakfast · is next"), after Going to bed ("Day closed · Back tomorrow"). "Drop anchor" is kept for drag gestures and never shows on the widget.

A widget runs with the app closed, so it can't ask Flutter anything. Android widgets also can't host custom views or smooth animation.

## Decision

1. **The app hands over a day plan; the phone only picks the line for now.** A pure Dart function (`lib/view/home_widget.dart`) turns the day on the phone (server day plus the outbox's logs, the same merge the alarms use) into a small JSON plan: today's log times and a list of **phases**, each starting at a time: gap since the last log ("since lunch"), the window opening ("Snack time", accent), the day closing (Going to bed, or the midnight auto-close) and the next day starting at the cutoff ("Breakfast · is next"). `WidgetPlanner` (`lib/home_widget/widget_planner.dart`) sends it over `build.didi.ankr/widget` whenever the day, the outbox, the zone or the sign-in changes, like `AlarmPlanner`; signing out clears it. The day's rules stay in Dart, tested there.
2. **Android draws it as one picture.** `AnkrWidget` (an `AppWidgetProvider`, Kotlin) keeps the plan in its own preferences, picks the phase for now, works out the gap text, and draws the whole widget into a bitmap (`WidgetArt`: Rhythm colours, Hanken Grotesk from the app's fonts, the wave, rope, knots and anchor) for one `ImageView`. The size is chosen from the widget's size in dp: wide (two columns) and tall (two rows) is the 2×2 art, wide only is 2×1, anything else is 1×1. A content description reads the same words for TalkBack.
3. **Fresh enough, cheaply.** It redraws when a plan arrives, when it's resized, after a reboot or app update, and on a non-waking alarm every 5 minutes (or at the next phase, if sooner) while a widget is on the home screen. A sleeping phone isn't woken for it, so the gap can lag a few minutes; it is right as soon as the screen is on.
4. **A tap** goes through `ShortcutActivity`'s Log food path, which hands `/add` to the running app without restarting it.
5. **Water is still.** No animation (widgets can't run it smoothly, and frame flipping costs battery).

## Reasons

- Keeping the rules in Dart means one implementation of "which day is it, what is next", already checked against the web's rules; Kotlin only compares a time with a list.
- One bitmap is the only way to draw the designed rope and wave in a widget; text drawn there uses the app's own font, which a widget's TextViews can't.

## Consequences

- Other sizes drawn on the canvas (3×2, 4×1, 4×2, 4×3, tall 1×2) are parked. A launcher that allows more than two cells gets the 2×2 art stretched.
- No dark version yet.
- The plan holds today's log times only (no names, photos or notes), kept in the app's private storage on the phone. Nothing new leaves the phone.
